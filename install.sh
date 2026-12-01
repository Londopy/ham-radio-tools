#!/usr/bin/env bash
# Installs the ham-radio-tools projects from their latest GitHub releases.
#
#   curl -fsSL https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.sh | bash
#   curl -fsSL https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.sh | bash -s -- --only ofm,hamzip
#
# Every download is checked against its release's SHA256SUMS.txt first.
# Binaries go to ~/.local/bin, Python tools are installed with pipx.
# Run it again to update everything.
#
# Options: --only a,b   --skip a,b   --list   --dry-run   --yes
set -euo pipefail

VERSION="0.1.0"

# install.ps1 has the same table; tests/tool-table.Tests.ps1 keeps them in step.
TOOLS=(ofm netcast hamzip undervoice b2trace gossipmesh wsprpool sitemon)

tool_repo() {
  echo "Londopy/$1"
}

tool_kind() {
  case "$1" in
    ofm | netcast | hamzip) echo binary ;;
    b2trace) echo targz ;;
    *) echo wheel ;;
  esac
}

# prints asset=installed-name, one line per file to install;
# nothing when the tool has no build for this CPU
tool_assets() {
  local name=$1 arch=$2 tag=$3
  local version=${tag#v}
  case "$name:$arch" in
    ofm:x86_64) echo "ofm-$tag-linux-x64=ofm" ;;
    netcast:x86_64) echo "netcast-$tag-linux-x64=netcast" ;;
    netcast:aarch64) echo "netcast-$tag-linux-arm64=netcast" ;;
    hamzip:x86_64 | hamzip:aarch64)
      echo "hamzip-$tag-linux-$arch=hamzip"
      echo "hamzip-gui-$tag-linux-$arch=hamzip-gui"
      ;;
    hamzip:armv7) echo "hamzip-$tag-linux-armv7=hamzip" ;;
    b2trace:x86_64) echo "b2trace-$tag-linux-amd64.tar.gz=b2trace" ;;
    b2trace:aarch64) echo "b2trace-$tag-linux-arm64.tar.gz=b2trace" ;;
    b2trace:armv7) echo "b2trace-$tag-linux-armv7.tar.gz=b2trace" ;;
    undervoice:* | gossipmesh:* | wsprpool:* | sitemon:*)
      echo "$name-$version-py3-none-any.whl=$name"
      ;;
  esac
}

# a 64-bit ARM kernel under a 32-bit userland (common on older Pi images)
# can only run the armv7 builds
map_arch() {
  local machine=$1 bits=$2
  case "$machine" in
    x86_64 | amd64) echo x86_64 ;;
    aarch64 | arm64)
      if [ "$bits" = 32 ]; then echo armv7; else echo aarch64; fi
      ;;
    armv7l | armv8l) echo armv7 ;;
    *) return 1 ;;
  esac
}

# "unknown" still gets the Python tools, which don't care about the CPU
detect_arch() {
  map_arch "$(uname -m)" "$(getconf LONG_BIT)" || echo unknown
}

expected_hash() {
  local sums=$1 name=$2 hash file
  while read -r hash file || [ -n "$hash" ]; do
    file=${file%$'\r'}
    file=${file#\*}
    if [ "$file" = "$name" ]; then
      echo "${hash,,}"
      return 0
    fi
  done < "$sums"
  return 1
}

verify_file() {
  local path=$1 name=$2 sums=$3 expected actual
  if ! expected=$(expected_hash "$sums" "$name"); then
    echo "SHA256SUMS.txt has no entry for $name; not installing it."
    return 1
  fi
  actual=$(sha256sum "$path" | cut -d' ' -f1)
  if [ "$actual" != "$expected" ]; then
    echo "SHA-256 mismatch for $name (expected $expected, got $actual)."
    return 1
  fi
}

select_tools() {
  local only=$1 skip=$2 name valid
  local -a wanted unwanted
  IFS=, read -ra wanted <<< "$only"
  IFS=, read -ra unwanted <<< "$skip"
  for name in "${wanted[@]}" "${unwanted[@]}"; do
    case " ${TOOLS[*]} " in
      *" $name "*) ;;
      *)
        valid=$(printf '%s, ' "${TOOLS[@]}")
        echo "Unknown tool '$name'. Valid names: ${valid%, }"
        return 1
        ;;
    esac
  done
  for name in "${TOOLS[@]}"; do
    if [ -n "$only" ] && [[ ",$only," != *",$name,"* ]]; then continue; fi
    if [[ ",$skip," == *",$name,"* ]]; then continue; fi
    echo "$name"
  done
}

# a tool this machine can't take is only an error when the user asked for it by name
skip_or_fail() {
  if [ "$1" = 1 ]; then echo failed; else echo skipped; fi
}

main() {
  echo "not implemented"
  return 1
}

[ -n "${HAM_RADIO_TOOLS_SOURCED:-}" ] || main "$@"
