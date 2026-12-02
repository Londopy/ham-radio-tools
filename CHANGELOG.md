# Changelog

All notable changes to ham-radio-tools are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). The section for a version is
what appears on its GitHub release page. Validated in CI by
[patchnotes](https://github.com/Londopy/patchnotes).

## [Unreleased]

## [0.1.0] - 2026-12-01

### Added

- `install.ps1` for Windows and `install.sh` for Linux and Raspberry Pi: one command that installs every tool with a build for the machine, from each tool's latest release.
- Every download is checked against its release's `SHA256SUMS.txt` before it is run or installed.
- `install.cmd`, for running the Windows installer with a double-click.
- Options to install only some tools, skip some, list them, or do a dry run.

[Unreleased]: https://github.com/Londopy/ham-radio-tools/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/Londopy/ham-radio-tools/releases/tag/v0.1.0
