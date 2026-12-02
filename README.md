# ham-radio-tools

[![CI](https://github.com/Londopy/ham-radio-tools/actions/workflows/ci.yml/badge.svg)](https://github.com/Londopy/ham-radio-tools/actions/workflows/ci.yml)
[![changelog](https://img.shields.io/endpoint?url=https://raw.githubusercontent.com/Londopy/ham-radio-tools/gh-pages/changelog-badge.json)](CHANGELOG.md)

**[Londopy](https://github.com/Londopy)'s amateur radio projects in one place: modems, Winlink tools, packet experiments and site monitoring.**

Eight projects for slow data links and the stations that run them. Each one lives in its
own repo; this page says what each is, how far along it is and where to get it. The AREDN
mesh projects are a family of their own, listed in
[ridgewarden](https://github.com/Londopy/ridgewarden).

> Several of these have only been tested in simulators and on the bench, not on the air.
> The table says which. Run the same version at both ends of a link.

## Install

One command installs every tool here that has a build for your machine. It takes the latest
release of each, checks every file it downloads from that release against the release's
`SHA256SUMS.txt` before using it, and installs for your user only: no admin prompt and no
`sudo`.

Windows, in PowerShell 5.1 or 7:

```powershell
irm https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.ps1 | iex
```

Linux and Raspberry Pi:

```bash
curl -fsSL https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.sh | bash
```

It lists what it is about to install and asks once before it does. Run the same command
again to update everything. If you would rather double-click, download `install.cmd` from
the [latest release](https://github.com/Londopy/ham-radio-tools/releases/latest).

To pick tools, pass options:

```powershell
& ([scriptblock]::Create((irm https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.ps1))) -Only ofm,hamzip
```

```bash
curl -fsSL https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.sh | bash -s -- --only ofm,hamzip
```

| Windows | Linux | What it does |
| --- | --- | --- |
| `-Only a,b` | `--only a,b` | Install only these tools |
| `-Skip a,b` | `--skip a,b` | Leave these out |
| `-List` | `--list` | Print the tools the script knows and stop |
| `-DryRun` | `--dry-run` | Show what would be downloaded and stop |
| `-Yes` | `--yes` | Don't ask before installing |

What each machine gets:

| Tool | Windows | Linux x64 | Linux ARM64 | Linux armv7 |
| --- | --- | --- | --- | --- |
| ofm | yes | yes | no build | no build |
| netcast | yes | yes | yes | no build |
| hamzip | yes | yes, with its window | yes, with its window | command line |
| undervoice | the window | command line | command line | command line |
| b2trace | yes | yes | yes | yes |
| gossipmesh, wsprpool, sitemon | with pipx | with pipx | with pipx | with pipx |

- **Python tools need pipx.** That is gossipmesh, wsprpool and sitemon everywhere, and
  undervoice on Linux. Without pipx they are skipped and the script prints the command
  that gets it. The script never installs Python or pipx itself.
- **Where things go.** On Windows, ofm, netcast, hamzip and undervoice install through
  their own per-user installers, and b2trace goes to `%LOCALAPPDATA%\Programs\b2trace`.
  On Linux, binaries go to `~/.local/bin`.
- **What it leaves alone.** It does not install Pat, Direwolf, VARA or rigctld, and it
  does not set up sound cards, PTT or sitemon's services. A tool that Scoop already
  manages is left for `scoop update`.
- **What is checked.** Every file the script takes from a tool's release has to match that
  release's `SHA256SUMS.txt`, or the tool is not installed. On Windows, ofm, netcast,
  hamzip and undervoice are then installed by their own verified `install.ps1`, which
  checks the installer it downloads the same way. The Python tools' dependencies come from
  PyPI through pipx and are not covered by those checksums.
- **The Windows downloads are not code-signed**, so SmartScreen may warn on first run.
- **Where it is tested.** CI runs the real install on Windows x64, Linux x64 and Linux
  ARM64 on every change and once a week. armv7 and Windows on ARM are supported but not
  run there.

## Projects

| Project | What it is | Links |
| --- | --- | --- |
| **[ofm](https://github.com/Londopy/ofm)**<br>[![release](https://img.shields.io/github/v/release/Londopy/ofm?label=release)](https://github.com/Londopy/ofm/releases/latest) | An open sound card modem for VHF/UHF FM radios that Pat can use in place of VARA FM: the same TCP ports and commands, with an open OFDM waveform on the air. Talks only to other ofm stations. Not tested on the air yet. `scoop install londopy/ofm` | [source](https://github.com/Londopy/ofm) · [releases](https://github.com/Londopy/ofm/releases) · [changelog](https://github.com/Londopy/ofm/blob/main/CHANGELOG.md) · [waveform](https://github.com/Londopy/ofm/blob/main/docs/waveform.md) |
| **[undervoice](https://github.com/Londopy/undervoice)**<br>[![release](https://img.shields.io/github/v/release/Londopy/undervoice?label=release)](https://github.com/Londopy/undervoice/releases/latest) | Sends your callsign, grid square and a short status under ordinary FM voice, as a slow spread-spectrum signal mixed in below the speech. Works through an unmodified radio and a sound card interface. A prototype, not on the air yet. `scoop install londopy/undervoice` for the window, `pip install undervoice[live]` for the command line | [source](https://github.com/Londopy/undervoice) · [releases](https://github.com/Londopy/undervoice/releases) · [changelog](https://github.com/Londopy/undervoice/blob/main/CHANGELOG.md) |
| **[hamzip](https://github.com/Londopy/hamzip)**<br>[![release](https://img.shields.io/github/v/release/Londopy/hamzip?label=release)](https://github.com/Londopy/hamzip/releases/latest) | Text compression for slow links. Both stations keep the same small language model, so a 174-byte sitrep goes out as 62 bytes. The output is an ordinary binary payload that rides on VARA, ARDOP, packet or FreeDATA. Has no error correction, so use it over links that guarantee delivery. | [source](https://github.com/Londopy/hamzip) · [releases](https://github.com/Londopy/hamzip/releases) · [changelog](https://github.com/Londopy/hamzip/blob/main/CHANGELOG.md) |
| **[netcast](https://github.com/Londopy/netcast)**<br>[![release](https://img.shields.io/github/v/release/Londopy/netcast?label=release)](https://github.com/Londopy/netcast/releases/latest) | Net control sends a Winlink message once over packet radio and every addressed station decodes it into its Pat inbox. Fountain coded, so one round of repair symbols fills every station's gaps at once. | [source](https://github.com/Londopy/netcast) · [releases](https://github.com/Londopy/netcast/releases) · [changelog](https://github.com/Londopy/netcast/blob/main/CHANGELOG.md) |
| **[b2trace](https://github.com/Londopy/b2trace)**<br>[![release](https://img.shields.io/github/v/release/Londopy/b2trace?label=release)](https://github.com/Londopy/b2trace/releases/latest) | A passive proxy between Pat and a VARA or ARDOP modem, or a packet TNC. It forwards every byte unchanged and records where the airtime went in each Winlink B2F session: handshake, proposals, messages, turnarounds and how long you were keyed. `go install github.com/Londopy/b2trace@latest` | [source](https://github.com/Londopy/b2trace) · [releases](https://github.com/Londopy/b2trace/releases) · [changelog](https://github.com/Londopy/b2trace/blob/main/CHANGELOG.md) |
| **[gossipmesh](https://github.com/Londopy/gossipmesh)**<br>[![release](https://img.shields.io/github/v/release/Londopy/gossipmesh?label=release)](https://github.com/Londopy/gossipmesh/releases/latest) | Gets a message to every station in a packet network with no routes, connections or per-packet ACKs. Every packet is a random mix of the message's blocks, and stations pass on fresh mixes of whatever they hear. Tested in a simulator and on a bench of three Direwolf modems, not on the air. `pip install "gossipmesh[all]"` | [source](https://github.com/Londopy/gossipmesh) · [releases](https://github.com/Londopy/gossipmesh/releases) · [changelog](https://github.com/Londopy/gossipmesh/blob/main/CHANGELOG.md) |
| **[wsprpool](https://github.com/Londopy/wsprpool)**<br>[![release](https://img.shields.io/github/v/release/Londopy/wsprpool?label=release)](https://github.com/Londopy/wsprpool/releases/latest) | Decodes WSPR signals that no single receiver can hear. It records the same slot from several public KiwiSDRs, lines them up by GPS time and adds their soft bits together before the decoder runs. `pip install wsprpool` | [source](https://github.com/Londopy/wsprpool) · [releases](https://github.com/Londopy/wsprpool/releases) · [changelog](https://github.com/Londopy/wsprpool/blob/main/CHANGELOG.md) |
| **[sitemon](https://github.com/Londopy/sitemon)**<br>[![release](https://img.shields.io/github/v/release/Londopy/sitemon?label=release)](https://github.com/Londopy/sitemon/releases/latest) | Monitoring for repeater sites. An agent on the Raspberry Pi at each site reads the battery, the shack temperature, the door, AllStar and the local AREDN node; a hub alerts people and shows every site on one page. `pip install "sitemon[tui]"`, then `sitemon demo` to try it with no Pi | [source](https://github.com/Londopy/sitemon) · [releases](https://github.com/Londopy/sitemon/releases) · [changelog](https://github.com/Londopy/sitemon/blob/main/CHANGELOG.md) |

## What goes with what

- **Winlink over Pat:** ofm is a modem Pat connects to, netcast delivers one message to
  many Pat inboxes, b2trace measures a session, and hamzip shrinks the text before it goes
  out.
- **Packet radio:** netcast and gossipmesh both run on a KISS TNC such as Direwolf.
- **Receive only:** wsprpool needs no license and no radio, only public KiwiSDRs.
- **Site upkeep:** sitemon.

The Windows builds of ofm and undervoice are also in
[scoop-bucket](https://github.com/Londopy/scoop-bucket).

## Issues and contributions

Bugs, questions and pull requests go to the project's own repo, where its contributing
guide is. This repo only holds the index.

## More from Londopy

[ridgewarden](https://github.com/Londopy/ridgewarden) ·
[mountain-tools](https://github.com/Londopy/mountain-tools) ·
[security-tools](https://github.com/Londopy/security-tools) ·
[medical-tools](https://github.com/Londopy/medical-tools) ·
[python-libraries](https://github.com/Londopy/python-libraries) ·
[agent-skills](https://github.com/Londopy/agent-skills) ·
[scoop-bucket](https://github.com/Londopy/scoop-bucket) ·
[everything, on londo.me](https://londo.me)

## License

This index is [MIT](LICENSE). Each project has its own license in its own repo.
