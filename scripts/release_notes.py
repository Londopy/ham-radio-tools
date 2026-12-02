#!/usr/bin/env python3
"""Build the GitHub release page for ham-radio-tools.

    python scripts/release_notes.py v0.2.0 dist --prev v0.1.0 --out body.md

`dist/` holds the files that go on the release: install.ps1, install.cmd and
install.sh. This script:

  1. writes dist/SHA256SUMS.txt (sha256sum format, so `sha256sum -c` works)
  2. writes the release body: intro, the CHANGELOG.md section verbatim, the
     install commands, how to verify, the checksums and the compare link
  3. writes title.txt next to the body ("ham-radio-tools v0.2.0", plus the
     release's name when the changelog gives one)

Exits 1 when CHANGELOG.md has no section for the version: better a failed
release than one with empty notes.

The same script as the other Londopy repos, without the torrents and the
download table: a release here is three small scripts, not an app.
"""
import argparse
import hashlib
import os
import re
import sys

APP = "ham-radio-tools"
REPO = "Londopy/ham-radio-tools"
INTRO = (
    "**ham-radio-tools** installs every Londopy amateur radio tool that has a build for "
    "your machine, with one command. "
    "See the [README](https://github.com/{repo}#install) for what each machine gets."
)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


HEADING = re.compile(r"^## +\[?([^\]\s]+)\]?[^\n]*$", re.M)


def changelog_section(text, version):
    """(date, release name, why, body) for `## [version]`, or None. Body is verbatim."""
    matches = list(HEADING.finditer(text))
    for i, m in enumerate(matches):
        if m.group(1).lstrip("vV") != version:
            continue
        date_m = re.search(r"\d{4}-\d{2}-\d{2}", m.group(0))
        end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
        body = text[m.end():end]
        # drop the compare-link footnotes that end a Keep a Changelog file,
        # and a trailing "---" separator
        body = re.sub(r"^\[[^\]]+\]:\s*\S+\s*$", "", body, flags=re.M)
        body = re.sub(r"\n-{3,}\s*$", "", body.rstrip()).strip("\n")
        # optional release name on the first line: *Name* or *Name* - why
        name = why = ""
        nm = re.match(r"\s*\*([^*\n]+)\*(?:\s+[\u2014-]+\s+(.*))?\s*(?:\n|$)", body)
        if nm:
            name, why = nm.group(1).strip(), (nm.group(2) or "").strip()
            body = body[nm.end():].strip("\n")
        return (date_m.group(0) if date_m else ""), name, why, body.strip()
    return None


def main():
    ap = argparse.ArgumentParser(description="Build the release page")
    ap.add_argument("tag")
    ap.add_argument("assets")
    ap.add_argument("--prev", default="", help="previous tag, for the compare link")
    ap.add_argument("--changelog", default="CHANGELOG.md")
    ap.add_argument("--out", default="body.md")
    ap.add_argument("--repo", default=REPO)
    a = ap.parse_args()
    tag, version = a.tag, a.tag.lstrip("vV")
    latest = f"https://github.com/{a.repo}/releases/latest/download"

    section = changelog_section(open(a.changelog, encoding="utf-8").read(), version)
    if section is None:
        print(f"release_notes: {a.changelog} has no section for {version}", file=sys.stderr)
        return 1
    date, rel_name, why, changes = section

    files = sorted(f for f in os.listdir(a.assets)
                   if os.path.isfile(os.path.join(a.assets, f)) and f != "SHA256SUMS.txt")
    sums = [(f, sha256(os.path.join(a.assets, f))) for f in files]
    with open(os.path.join(a.assets, "SHA256SUMS.txt"), "w", encoding="utf-8", newline="\n") as fh:
        for f, digest in sums:
            fh.write(f"{digest}  {f}\n")

    title = f"{APP} {tag}" + (f" - {rel_name}" if rel_name else "")
    out = []
    if rel_name:
        out += [f"*{rel_name}* - {why}" if why else f"*{rel_name}*", ""]
    out += [INTRO.format(repo=a.repo), ""]
    out += [f"## What's new in {version}" + (f" ({date})" if date else ""), "", changes, ""]

    out += ["## Install", "",
            "**Windows**, in PowerShell 5.1 or 7:", "",
            "```powershell", f"irm {latest}/install.ps1 | iex", "```", "",
            "**Linux and Raspberry Pi:**", "",
            "```bash", f"curl -fsSL {latest}/install.sh | bash", "```", "",
            "Both list what they are about to install and ask once. Every download is checked against its "
            "release's `SHA256SUMS.txt` first, and nothing needs admin or `sudo`. To run the Windows installer "
            "with a double-click, download `install.cmd` from this release.", ""]

    out += ["## Verify a download", "",
            "`SHA256SUMS.txt` lists the SHA-256 of every file on this release. In PowerShell, next to the download:", "",
            "```powershell", "(Get-FileHash .\\install.ps1 -Algorithm SHA256).Hash.ToLower()", "```", "",
            "and compare it with that file's line below. On Linux: "
            "`sha256sum -c SHA256SUMS.txt --ignore-missing`.", "",
            "<details><summary>Checksums</summary>", "", "```"]
    out += [f"{digest}  {f}" for f, digest in sums]
    out += ["```", "", "</details>", "", "---", ""]

    if a.prev:
        out.append(f"**Full changelog:** https://github.com/{a.repo}/compare/{a.prev}...{tag}")
    else:
        out.append(f"**Full changelog:** https://github.com/{a.repo}/commits/{tag}")
    out += ["", f"[README](https://github.com/{a.repo}#readme) | "
            f"[Changelog](https://github.com/{a.repo}/blob/main/CHANGELOG.md) | "
            f"[Report a problem](https://github.com/{a.repo}/issues/new/choose)"]

    with open(a.out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out) + "\n")
    with open(os.path.join(os.path.dirname(os.path.abspath(a.out)), "title.txt"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(title + "\n")
    print(f"wrote {a.out}, title.txt and SHA256SUMS.txt ({len(sums)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
