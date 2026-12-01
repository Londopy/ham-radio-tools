# Contributing to ham-radio-tools

Issues and pull requests are welcome. This repo holds the project index and the install
scripts. A bug in one of the tools belongs in that tool's own repo.

## The one rule

Nothing is run, unpacked or installed before its SHA-256 matches the entry in that
release's `SHA256SUMS.txt`. A change that adds a download adds its check, and a test that
a bad hash stops it.

## Before you open a pull request

- PowerShell tests: `Invoke-Pester tests` with Pester 5. `install.ps1` has to work in
  Windows PowerShell 5.1 and PowerShell 7, so run them in both if you can.
- Bash tests: `bats tests/install.bats` with bats 1.5 or newer.
- Lint: `Invoke-ScriptAnalyzer -Path install.ps1 -Severity Warning,Error` and
  `shellcheck install.sh`.
- Try it: `./install.ps1 -DryRun` and `bash install.sh --dry-run` list what would be
  downloaded and install nothing.
- `install.ps1` and `install.sh` each carry the table of tools. Change both, and the
  project table in the README; `tests/tool-table.Tests.ps1` fails when they disagree.
- Add a line under `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md) if the change is
  something a user would notice. The changelog is checked in CI by
  [patchnotes](https://github.com/Londopy/patchnotes).
- Fill in the pull request template, including the **AI tools** section.
- Sign the [CLA](CLA.md) when the check asks (once).

## AI-assisted contributions

You may use AI tools to help write a contribution. Three rules, which the
CLA makes binding:

- **Say so in the pull request.** The template has a section for it: which
  tool, and what it did (drafted the change, wrote the tests, explained the
  code, translated the docs, wrote the description). "None" is a fine answer.
  A check on every pull request fails until the section is filled in.
- **You are the author.** Read and understand everything the tool produced
  before you submit it; you are answerable for it in review exactly as for
  code you typed. A pull request whose author cannot explain a change is
  sent back. Commits and files name people, not tools: an AI tool is never
  listed as an author or co-author, and commits carry no "Generated with"
  footers. The check rejects both.
- **No laundering.** Do not submit output that reproduces someone else's
  work under a license incompatible with this project's license, or that you
  have no right to license. If a tool hands you a recognizable chunk of
  another project, leave it out.

An undisclosed AI-assisted contribution is closed when discovered, whatever
its quality. Disclosed ones are reviewed like any other, and labeled
`ai-assisted`: the tests are the bar.

The same goes for issues: if an AI tool wrote or summarized a bug report,
say so in it.

## Contributor License Agreement

Your first pull request gets a comment from the CLA check asking you to
accept [`CLA.md`](CLA.md) by replying with one sentence. You keep the
copyright in your work; the agreement gives the project a license to
distribute it under its license (or another OSI-approved license, never a
proprietary one) and a patent license for what your contribution
necessarily uses, and it records that the work is yours to give,
AI-assisted or not. Every author of a commit in the pull request signs once,
and that covers all their later pull requests. Companies contributing on
behalf of employees can open an issue naming the covered accounts instead.
