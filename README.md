# ham-radio-tools

**[Londopy](https://github.com/Londopy)'s amateur radio projects in one place: modems, Winlink tools, packet experiments and site monitoring.**

Eight projects for slow data links and the stations that run them. Each one lives in its
own repo; this page says what each is, how far along it is and where to get it. The AREDN
mesh projects are a family of their own, listed in
[ridgewarden](https://github.com/Londopy/ridgewarden).

> Several of these have only been tested in simulators and on the bench, not on the air.
> The table says which. Run the same version at both ends of a link.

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
