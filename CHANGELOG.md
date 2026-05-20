# Changelog

All notable changes to this project are documented here.
Format based on [Keep a Changelog](https://keepachangelog.com/);
this project follows [Semantic Versioning](https://semver.org/).

## [0.2.0] - 2026-05-20

### Added

- bold red bell icon when claude panes need attention

## [0.1.2] - 2026-05-20

### Fixed

- strip newlines from prompt before TSV output

## [0.1.1] - 2026-05-20

### Fixed

- don't clear attn flag on PostToolUse
- unify attention flag in pane JSON to keep status line and picker in sync

## [0.1.0] - 2026-05-20

### Added

- per-event hooks for finer state tracking, plus picker auto-clear waiting

## [0.0.1] - 2026-05-20

### Added

- add publish.sh for conventional-commit driven releases
- auto-install hooks on first plugin load
- color-code state in picker and stop notifications from clobbering idle
- add session name detection and SessionStart hook
- initial commit

### Fixed

- read session_id from hook payload instead of stale env var

