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

is_tool() {
  local t
  for t in "${TOOLS[@]}"; do
    if [ "$t" = "$1" ]; then return 0; fi
  done
  return 1
}

select_tools() {
  local only=$1 skip=$2 name valid
  local -a wanted unwanted
  IFS=, read -ra wanted <<< "$only"
  IFS=, read -ra unwanted <<< "$skip"
  for name in "${wanted[@]}" "${unwanted[@]}"; do
    if ! is_tool "$name"; then
      valid=$(printf '%s, ' "${TOOLS[@]}")
      echo "Unknown tool '$name'. Valid names: ${valid%, }"
      return 1
    fi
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

fetch() {
  curl -fsSL --connect-timeout 15 --max-time 300 -o "$2" "$1"
}

# reads the tag from the releases/latest redirect, which doesn't count against
# the GitHub API's 60 requests an hour
latest_tag() {
  local repo=$1 headers location tag
  if ! headers=$(curl -sSI --connect-timeout 15 --max-time 60 "https://github.com/$repo/releases/latest"); then
    return 1
  fi
  location=$(printf '%s\n' "$headers" | tr -d '\r' | sed -n 's/^[Ll]ocation: //p' | tail -n 1)
  tag=${location##*/}
  if [[ "$location" == */releases/tag/* && "$tag" =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "$tag"
  else
    echo "$repo has no published release" >&2
    return 1
  fi
}

have_pipx() {
  command -v pipx > /dev/null 2>&1
}

# ldconfig is in /sbin, which is not on every user's PATH
have_portaudio() {
  local libs
  libs=$({ ldconfig -p || /sbin/ldconfig -p; } 2> /dev/null) || return 1
  [[ $libs == *libportaudio* ]]
}

confirm() {
  local tty=${HAM_RADIO_TOOLS_TTY:-/dev/tty} answer=""
  if ! { : < "$tty"; } 2> /dev/null; then
    echo "No terminal to ask on. Run again with --yes to install without asking."
    return 1
  fi
  printf 'Install the tools listed above? [y/N] ' >&2
  read -r answer < "$tty" || true
  [[ "$answer" == [yY]* ]]
}

# copy then rename, so a tool that is running right now can still be replaced
put_in_bin() {
  local src=$1 target=$2 bin="$HOME/.local/bin"
  mkdir -p "$bin" \
    && cp "$src" "$bin/$target.new" \
    && chmod 755 "$bin/$target.new" \
    && mv -f "$bin/$target.new" "$bin/$target"
}

shadow_note() {
  local command=$1 bin=$2 found
  found=$(command -v "$command" 2> /dev/null || true)
  if [ -n "$found" ] && [ "$found" != "$bin/$command" ]; then
    echo "another copy comes first on PATH: $found"
  fi
}

# downloads, verifies and installs every file of one tool. Prints a note for
# the summary (often empty); on failure prints the reason and returns 1.
# Runs with errexit off (the caller tests its status), so each step that can
# fail is checked here by hand.
install_files() {
  local name=$1 tag=$2 assets=$3 tmp=$4
  local repo dir sums base line asset target file found spec note=""
  repo=$(tool_repo "$name")
  dir="$tmp/$name"
  sums="$dir/SHA256SUMS.txt"
  base="https://github.com/$repo/releases/download/$tag"
  if ! mkdir -p "$dir"; then
    echo "could not create $dir"
    return 1
  fi
  if ! fetch "$base/SHA256SUMS.txt" "$sums"; then
    echo "could not get SHA256SUMS.txt for $repo $tag, so nothing from it can be verified"
    return 1
  fi
  while IFS= read -r line; do
    asset=${line%%=*}
    target=${line#*=}
    file="$dir/$asset"
    echo "Downloading $asset ..." >&2
    if ! fetch "$base/$asset" "$file"; then
      echo "could not download $asset"
      return 1
    fi
    verify_file "$file" "$asset" "$sums" || return 1
    case "$(tool_kind "$name")" in
      binary)
        if ! put_in_bin "$file" "$target"; then
          echo "could not write $HOME/.local/bin/$target"
          return 1
        fi
        ;;
      targz)
        if ! tar -xzf "$file" -C "$dir"; then
          echo "could not unpack $asset"
          return 1
        fi
        found=$(find "$dir" -type f -name "$target" | head -n 1)
        if [ -z "$found" ]; then
          echo "$asset has no $target in it"
          return 1
        fi
        if ! put_in_bin "$found" "$target"; then
          echo "could not write $HOME/.local/bin/$target"
          return 1
        fi
        ;;
      wheel)
        spec=$file
        if [ "$name" = undervoice ]; then spec="${file}[live]"; fi
        if ! pipx install --force "$spec" >&2; then
          echo "pipx install failed for $name"
          return 1
        fi
        ;;
    esac
  done <<< "$assets"
  local bin="$HOME/.local/bin"
  # pipx puts programs there too unless PIPX_BIN_DIR says otherwise
  if [ "$(tool_kind "$name")" = wheel ]; then bin=${PIPX_BIN_DIR:-$bin}; fi
  note=$(shadow_note "$name" "$bin")
  if [ "$name" = undervoice ] && ! have_portaudio; then
    note="${note:+$note; }needs PortAudio: sudo apt install libportaudio2"
  fi
  echo "$note"
}

# prints name<TAB>state<TAB>version<TAB>note and always returns 0:
# one tool failing must not stop the others
install_tool() {
  local name=$1 arch=$2 named=$3 tmp=$4 tag assets note
  if ! tag=$(latest_tag "$(tool_repo "$name")" 2>&1); then
    printf '%s\tfailed\t\tlatest release not found: %s\n' "$name" "${tag//$'\n'/ }"
    return 0
  fi
  assets=$(tool_assets "$name" "$arch" "$tag")
  if [ -z "$assets" ]; then
    printf '%s\t%s\t%s\tno build for %s\n' "$name" "$(skip_or_fail "$named")" "$tag" "$arch"
    return 0
  fi
  if [ "$(tool_kind "$name")" = wheel ] && ! have_pipx; then
    printf '%s\t%s\t%s\tneeds pipx: sudo apt install pipx\n' "$name" "$(skip_or_fail "$named")" "$tag"
    return 0
  fi
  if note=$(install_files "$name" "$tag" "$assets" "$tmp"); then
    printf '%s\tinstalled\t%s\t%s\n' "$name" "$tag" "${note//$'\n'/ }"
  else
    printf '%s\tfailed\t%s\t%s\n' "$name" "$tag" "${note//$'\n'/ }"
  fi
}

# one line of the "about to install" list
plan_line() {
  local name=$1 arch=$2 tag assets
  if ! tag=$(latest_tag "$(tool_repo "$name")" 2>&1); then
    echo "latest release not found: ${tag//$'\n'/ }"
    return 0
  fi
  assets=$(tool_assets "$name" "$arch" "$tag" | cut -d= -f1 | tr '\n' ' ')
  assets=${assets% }
  echo "$tag  ${assets:-no build for $arch}"
}

print_summary() {
  local results=$1
  echo
  printf '%-12s %-10s %-9s %s\n' Tool State Version Note
  printf '%s' "$results" | awk -F'\t' '{ printf "%-12s %-10s %-9s %s\n", $1, $2, $3, $4 }'
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *)
      echo
      echo "$HOME/.local/bin is not on your PATH. Add this line to ~/.profile:"
      # shellcheck disable=SC2016  # the user's shell should expand these, not this one
      echo '  export PATH="$HOME/.local/bin:$PATH"'
      ;;
  esac
}

main() {
  local only="" skip="" list=0 dry_run=0 yes=0 named=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --only | --skip)
        if [ $# -lt 2 ]; then
          echo "$1 needs a list of tools, for example $1 ofm,hamzip"
          return 1
        fi
        if [ "$1" = --only ]; then only=$2; else skip=$2; fi
        shift 2
        ;;
      --list) list=1; shift ;;
      --dry-run) dry_run=1; shift ;;
      --yes) yes=1; shift ;;
      *)
        echo "Unknown option '$1'. Options: --only a,b  --skip a,b  --list  --dry-run  --yes"
        return 1
        ;;
    esac
  done
  if [ -n "$only" ]; then named=1; fi

  local selected name
  if ! selected=$(select_tools "$only" "$skip"); then
    echo "$selected"
    return 1
  fi
  if [ -z "$selected" ]; then
    echo "No tools selected. Check --only and --skip."
    return 1
  fi
  if [ "$list" = 1 ]; then
    while IFS= read -r name; do
      printf '%-12s %-8s %s\n' "$name" "$(tool_kind "$name")" "$(tool_repo "$name")"
    done <<< "$selected"
    return 0
  fi

  local arch
  arch=$(detect_arch)
  echo "ham-radio-tools installer $VERSION ($arch)"
  while IFS= read -r name; do
    printf '  %-12s %s\n' "$name" "$(plan_line "$name" "$arch")"
  done <<< "$selected"
  if [ "$dry_run" = 1 ]; then return 0; fi

  local reply
  if [ "$yes" != 1 ] && ! reply=$(confirm); then
    if [ -n "$reply" ]; then
      echo "$reply"
      return 1
    fi
    echo "Nothing was installed."
    return 0
  fi

  TMP_DIR=$(mktemp -d)
  trap 'rm -rf "$TMP_DIR"' EXIT
  local results="" line state total=0
  local -a failed=()
  while IFS= read -r name; do
    line=$(install_tool "$name" "$arch" "$named" "$TMP_DIR" < /dev/null)
    results+="$line"$'\n'
    total=$((total + 1))
    state=$(printf '%s' "$line" | cut -f2)
    if [ "$state" = failed ]; then failed+=("$name"); fi
  done <<< "$selected"
  print_summary "$results"

  if [ "${#failed[@]}" -gt 0 ]; then
    local names
    names=$(printf '%s, ' "${failed[@]}")
    echo
    echo "${#failed[@]} of $total tools failed: ${names%, }"
    return 1
  fi
}

{ [ -n "${HAM_RADIO_TOOLS_SOURCED:-}" ] || main "$@"; }
