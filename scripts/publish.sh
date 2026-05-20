#!/usr/bin/env sh
# publish.sh — bump semver, update CHANGELOG.md, tag, push.
#
# Reads conventional-commit subjects since the last v* tag:
#   feat:        → minor
#   fix:         → patch
#   feat!:/fix!: → major
#   "BREAKING CHANGE:" in commit body → major
# Anything else (chore, docs, refactor, etc.) is ignored unless paired with
# the above. If no feat/fix/breaking commits exist since the last tag, the
# script exits without doing anything.
#
# Usage:
#   ./scripts/publish.sh            run interactively, asks before push
#   ./scripts/publish.sh --dry-run  show what would happen, change nothing
#   ./scripts/publish.sh --yes      skip the confirmation prompt

set -eu

cd "$(git rev-parse --show-toplevel)"

DRY_RUN=0
ASSUME_YES=0
for arg in "$@"; do
    case "$arg" in
        --dry-run|-n) DRY_RUN=1 ;;
        --yes|-y)     ASSUME_YES=1 ;;
        -h|--help)
            cat <<EOF
Usage: $0 [--dry-run|-n] [--yes|-y]

  --dry-run  show planned bump + changelog without committing
  --yes      skip the y/N confirmation before commit/tag/push
EOF
            exit 0 ;;
        *) echo "unknown arg: $arg" >&2; exit 2 ;;
    esac
done

# 1. Refuse on a dirty tree
if [ -n "$(git status --porcelain)" ]; then
    echo "publish.sh: working tree not clean — commit or stash first" >&2
    exit 1
fi

# 2. Find the last semver tag
last_tag="$(git tag --list 'v[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname | head -1)"
if [ -n "$last_tag" ]; then
    cur_ver="${last_tag#v}"
    range="${last_tag}..HEAD"
else
    cur_ver="0.0.0"
    range="HEAD"
fi

subjects="$(git log --format='%s' "$range" 2>/dev/null || true)"
if [ -z "$subjects" ]; then
    echo "publish.sh: no new commits since ${last_tag:-<repo start>}"
    exit 0
fi

# 3. Determine bump type by scanning subjects + bodies
bump="$(printf '%s\n' "$subjects" | awk '
    function setbump(b) {
        if (b == "major")                                  cur = "major"
        else if (b == "minor" && cur != "major")           cur = "minor"
        else if (b == "patch" && cur != "major" && cur != "minor") cur = "patch"
    }
    /^[a-zA-Z]+(\([^)]*\))?!:/  { setbump("major"); next }
    /^feat(\([^)]*\))?:/         { setbump("minor"); next }
    /^fix(\([^)]*\))?:/          { setbump("patch"); next }
    END { print cur }
')"

# BREAKING CHANGE: in any commit body forces major
if git log --format='%b' "$range" | awk '/^BREAKING[ -]CHANGE:/{found=1} END{exit !found}'; then
    bump="major"
fi

if [ -z "$bump" ]; then
    echo "publish.sh: no feat/fix/breaking commits since ${last_tag:-<repo start>} — nothing to release"
    exit 0
fi

# 4. Compute next version
maj="$(printf '%s' "$cur_ver" | cut -d. -f1)"
min="$(printf '%s' "$cur_ver" | cut -d. -f2)"
pat="$(printf '%s' "$cur_ver" | cut -d. -f3)"
case "$bump" in
    major) maj=$((maj + 1)); min=0; pat=0 ;;
    minor) min=$((min + 1)); pat=0 ;;
    patch) pat=$((pat + 1)) ;;
esac
new_ver="${maj}.${min}.${pat}"
new_tag="v${new_ver}"
today="$(date +%Y-%m-%d)"

# 5. Build the new changelog section into a temp file
section_file="$(mktemp -t tmux-claude-publish.XXXXXX)"
trap 'rm -f "$section_file" CHANGELOG.md.new' EXIT INT HUP TERM

build_section() {
    {
        printf '## [%s] - %s\n\n' "$new_ver" "$today"

        breaking="$(printf '%s\n' "$subjects" | awk '/^[a-zA-Z]+(\([^)]*\))?!:/' || true)"
        breaking_body="$(git log --format='%h %s%n%b' "$range" | awk '/^BREAKING[ -]CHANGE:/{print prev} {prev=$0}' || true)"
        if [ -n "$breaking" ] || [ -n "$breaking_body" ]; then
            printf '### Breaking\n\n'
            [ -n "$breaking" ]      && printf '%s\n' "$breaking"      | sed 's/^/- /'
            [ -n "$breaking_body" ] && printf '%s\n' "$breaking_body" | sed 's/^/- /'
            printf '\n'
        fi

        feats="$(printf '%s\n' "$subjects" | awk '/^feat(\([^)]*\))?:/' || true)"
        if [ -n "$feats" ]; then
            printf '### Added\n\n'
            printf '%s\n' "$feats" | sed -E 's/^feat(\([^)]*\))?: */- /'
            printf '\n'
        fi

        fixes="$(printf '%s\n' "$subjects" | awk '/^fix(\([^)]*\))?:/' || true)"
        if [ -n "$fixes" ]; then
            printf '### Fixed\n\n'
            printf '%s\n' "$fixes" | sed -E 's/^fix(\([^)]*\))?: */- /'
            printf '\n'
        fi
    } > "$section_file"
}

# Reset CHANGELOG.md to its committed state (or remove if untracked) so we
# can cleanly re-prepend after editing the version.
reset_changelog() {
    if git ls-files --error-unmatch CHANGELOG.md >/dev/null 2>&1; then
        git checkout -- CHANGELOG.md
    else
        rm -f CHANGELOG.md
    fi
}

apply_changelog() {
    if [ ! -f CHANGELOG.md ]; then
        {
            printf '# Changelog\n\n'
            printf 'All notable changes to this project are documented here.\n'
            printf 'Format based on [Keep a Changelog](https://keepachangelog.com/);\n'
            printf 'this project follows [Semantic Versioning](https://semver.org/).\n\n'
            cat "$section_file"
        } > CHANGELOG.md
    else
        insert_line="$(awk '/^## \[/{print NR; exit}' CHANGELOG.md)"
        if [ -n "$insert_line" ]; then
            head -n $((insert_line - 1)) CHANGELOG.md     > CHANGELOG.md.new
            cat "$section_file"                           >> CHANGELOG.md.new
            tail -n +"$insert_line" CHANGELOG.md          >> CHANGELOG.md.new
            mv CHANGELOG.md.new CHANGELOG.md
        else
            cat "$section_file" >> CHANGELOG.md
        fi
    fi
}

show_plan() {
    printf '\n'
    printf '==> Last tag:    %s\n' "${last_tag:-<none>}"
    printf '==> Bump type:   %s\n' "$bump"
    printf '==> New version: %s\n' "$new_tag"
    printf '==> Commits since last tag:\n'
    printf '%s\n' "$subjects" | sed 's/^/   • /'
    printf '\n==> Changelog section preview:\n'
    sed 's/^/   | /' "$section_file"
    printf '\n'
}

build_section
apply_changelog
show_plan

# 7. Dry-run: revert and exit
if [ "$DRY_RUN" -eq 1 ]; then
    echo "(dry-run) reverting CHANGELOG.md changes"
    reset_changelog
    exit 0
fi

# 8. Confirm — y/n/e loop (e = edit version manually)
if [ "$ASSUME_YES" -eq 0 ]; then
    while :; do
        printf 'Publish (y) / abort (n) / edit version (e)? [y/N/e] '
        read -r ans
        case "$ans" in
            y|Y|yes|YES) break ;;
            e|E|edit|EDIT)
                printf 'New version (without v prefix, e.g. 1.2.3): '
                read -r manual_ver
                if ! printf '%s' "$manual_ver" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$'; then
                    echo "  invalid semver: $manual_ver" >&2
                    continue
                fi
                if git rev-parse --verify "v${manual_ver}" >/dev/null 2>&1; then
                    echo "  tag v${manual_ver} already exists" >&2
                    continue
                fi
                new_ver="$manual_ver"
                new_tag="v${new_ver}"
                bump="manual"
                reset_changelog
                build_section
                apply_changelog
                show_plan
                ;;
            n|N|no|NO|"")
                echo "aborted."
                reset_changelog
                exit 0
                ;;
            *) echo "  please answer y, n, or e" ;;
        esac
    done
fi

# 10. Commit, tag, push
git add CHANGELOG.md
git commit -m "chore(release): ${new_tag}"
git tag -a "${new_tag}" -m "Release ${new_tag}"

if git remote get-url origin >/dev/null 2>&1; then
    cur_branch="$(git rev-parse --abbrev-ref HEAD)"
    git push origin "$cur_branch"
    git push origin "${new_tag}"
    printf '==> Published %s to origin\n' "${new_tag}"
else
    printf '==> No origin remote — tag created locally only\n'
fi
