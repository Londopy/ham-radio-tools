bats_require_minimum_version 1.5.0

setup() {
  export HAM_RADIO_TOOLS_SOURCED=1
  source "$BATS_TEST_DIRNAME/../install.sh"
  # the script turns these on for itself. bats needs -e left on (it is how a
  # failed assertion fails the test) but trips over the other two.
  set +u
  set +o pipefail
}

@test "map_arch: 64-bit x86" {
  run map_arch x86_64 64
  [ "$output" = x86_64 ]
}

@test "map_arch: 64-bit ARM" {
  run map_arch aarch64 64
  [ "$output" = aarch64 ]
}

@test "map_arch: 64-bit ARM kernel with 32-bit userland is armv7" {
  run map_arch aarch64 32
  [ "$output" = armv7 ]
}

@test "map_arch: armv7l" {
  run map_arch armv7l 32
  [ "$output" = armv7 ]
}

@test "map_arch: unknown CPU fails" {
  run map_arch riscv64 64
  [ "$status" -eq 1 ]
}

@test "tool_assets: tag is filled" {
  run tool_assets b2trace aarch64 v0.4.0
  [ "$output" = "b2trace-v0.4.0-linux-arm64.tar.gz=b2trace" ]
}

@test "tool_assets: wheel uses the version without v" {
  run tool_assets sitemon armv7 v0.5.1
  [ "$output" = "sitemon-0.5.1-py3-none-any.whl=sitemon" ]
}

@test "tool_assets: hamzip gets its GUI where one exists" {
  run tool_assets hamzip aarch64 v0.3.0
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "hamzip-v0.3.0-linux-aarch64=hamzip" ]
  [ "${lines[1]}" = "hamzip-gui-v0.3.0-linux-aarch64=hamzip-gui" ]
}

@test "tool_assets: hamzip on armv7 has no GUI" {
  run tool_assets hamzip armv7 v0.3.0
  [ "${#lines[@]}" -eq 1 ]
}

@test "tool_assets: ofm has no ARM build" {
  run tool_assets ofm aarch64 v0.2.0
  [ -z "$output" ]
}

@test "tool_assets: netcast has no armv7 build" {
  run tool_assets netcast armv7 v0.3.0
  [ -z "$output" ]
}

@test "expected_hash: CRLF, star prefix and uppercase hex" {
  printf 'ABC123 *a.bin\r\ndef456  b.bin\r\n' > "$BATS_TEST_TMPDIR/sums"
  run expected_hash "$BATS_TEST_TMPDIR/sums" a.bin
  [ "$output" = abc123 ]
  run expected_hash "$BATS_TEST_TMPDIR/sums" b.bin
  [ "$output" = def456 ]
}

@test "expected_hash: a name that is only part of another does not match" {
  printf 'abc123  hamzip-gui-v0.3.0-linux-aarch64\n' > "$BATS_TEST_TMPDIR/sums"
  run expected_hash "$BATS_TEST_TMPDIR/sums" v0.3.0-linux-aarch64
  [ "$status" -eq 1 ]
}

@test "verify_file: a matching hash passes" {
  d="$BATS_TEST_TMPDIR/has space"
  mkdir -p "$d"
  printf hello > "$d/a.bin"
  printf '%s  a.bin\n' "$(sha256sum "$d/a.bin" | cut -d' ' -f1)" > "$d/sums"
  run verify_file "$d/a.bin" a.bin "$d/sums"
  [ "$status" -eq 0 ]
}

@test "verify_file: a different hash fails" {
  printf hello > "$BATS_TEST_TMPDIR/a.bin"
  printf '%064d  a.bin\n' 0 > "$BATS_TEST_TMPDIR/sums"
  run verify_file "$BATS_TEST_TMPDIR/a.bin" a.bin "$BATS_TEST_TMPDIR/sums"
  [ "$status" -eq 1 ]
  [[ "$output" == *mismatch* ]]
}

@test "verify_file: a missing entry fails" {
  printf hello > "$BATS_TEST_TMPDIR/a.bin"
  : > "$BATS_TEST_TMPDIR/sums"
  run verify_file "$BATS_TEST_TMPDIR/a.bin" a.bin "$BATS_TEST_TMPDIR/sums"
  [ "$status" -eq 1 ]
  [[ "$output" == *"no entry"* ]]
}

@test "select_tools: all eight by default" {
  run select_tools "" ""
  [ "${#lines[@]}" -eq 8 ]
}

@test "select_tools: only keeps the named tools" {
  run select_tools "ofm,hamzip" ""
  [ "$output" = $'ofm\nhamzip' ]
}

@test "select_tools: skip leaves a tool out" {
  run select_tools "" "ofm"
  [ "${#lines[@]}" -eq 7 ]
  [[ $'\n'"$output"$'\n' != *$'\n'ofm$'\n'* ]]
}

@test "select_tools: a typo fails and lists valid names" {
  run select_tools "ofn" ""
  [ "$status" -eq 1 ]
  [[ "$output" == *ofn* ]]
  [[ "$output" == *ofm* ]]
}

@test "skip_or_fail: a tool the machine cannot take is skipped" {
  run skip_or_fail 0
  [ "$output" = skipped ]
}

@test "skip_or_fail: a tool named by the user is failed" {
  run skip_or_fail 1
  [ "$output" = failed ]
}

@test "a script cut off before its last line runs nothing" {
  head -n -1 "$BATS_TEST_DIRNAME/../install.sh" > "$BATS_TEST_TMPDIR/cut.sh"
  unset HAM_RADIO_TOOLS_SOURCED
  run bash "$BATS_TEST_TMPDIR/cut.sh"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

use_temp_home() {
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
}

# replaces the network: fetch serves the files in $FAKE_RELEASE and a
# SHA256SUMS.txt computed from them, and every repo's latest tag is $1
serve_fake_release() {
  FAKE_TAG=$1
  FAKE_RELEASE="$BATS_TEST_TMPDIR/release"
  mkdir -p "$FAKE_RELEASE"
  latest_tag() { echo "$FAKE_TAG"; }
  fetch() {
    local name=${1##*/}
    if [ "$name" = SHA256SUMS.txt ]; then
      (cd "$FAKE_RELEASE" && sha256sum -- *) > "$2"
    else
      cp "$FAKE_RELEASE/$name" "$2"
    fi
  }
}

fake_binary() {
  printf '#!/bin/sh\necho %s\n' "$1" > "$FAKE_RELEASE/$1"
}

@test "confirm: no terminal and no --yes refuses" {
  HAM_RADIO_TOOLS_TTY=/nonexistent/tty run confirm
  [ "$status" -eq 1 ]
  [[ "$output" == *"--yes"* ]]
}

@test "confirm: y continues" {
  printf 'y\n' > "$BATS_TEST_TMPDIR/tty"
  HAM_RADIO_TOOLS_TTY="$BATS_TEST_TMPDIR/tty" run confirm
  [ "$status" -eq 0 ]
}

@test "confirm: anything else stops" {
  printf 'n\n' > "$BATS_TEST_TMPDIR/tty"
  HAM_RADIO_TOOLS_TTY="$BATS_TEST_TMPDIR/tty" run confirm
  [ "$status" -eq 1 ]
}

@test "install_tool: a network failure is failed, and the function still returns 0" {
  latest_tag() { echo "timed out" >&2; return 1; }
  run --separate-stderr install_tool b2trace x86_64 0 "$BATS_TEST_TMPDIR"
  [ "$status" -eq 0 ]
  [[ "$output" == b2trace$'\t'failed*"timed out"* ]]
}

@test "install_tool: no build is skipped by default" {
  latest_tag() { echo v0.2.0; }
  run --separate-stderr install_tool ofm aarch64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == ofm$'\t'skipped* ]]
}

@test "install_tool: no build is failed when the tool was named" {
  latest_tag() { echo v0.2.0; }
  run --separate-stderr install_tool ofm aarch64 1 "$BATS_TEST_TMPDIR"
  [[ "$output" == ofm$'\t'failed* ]]
}

@test "install_tool: a wheel without pipx is skipped with the hint" {
  latest_tag() { echo v0.3.0; }
  have_pipx() { return 1; }
  run --separate-stderr install_tool gossipmesh x86_64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == gossipmesh$'\t'skipped*pipx* ]]
}

@test "install_tool: a checksum mismatch is failed and nothing lands in ~/.local/bin" {
  use_temp_home
  latest_tag() { echo v0.3.0; }
  fetch() {
    case "$1" in
      *SHA256SUMS.txt) printf '%064d  netcast-v0.3.0-linux-x64\n' 0 > "$2" ;;
      *) printf payload > "$2" ;;
    esac
  }
  run --separate-stderr install_tool netcast x86_64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == netcast$'\t'failed*mismatch* ]]
  [ ! -e "$HOME/.local/bin/netcast" ]
}

@test "install_tool: a verified binary lands in ~/.local/bin and can run" {
  use_temp_home
  serve_fake_release v0.3.0
  fake_binary netcast-v0.3.0-linux-x64
  run --separate-stderr install_tool netcast x86_64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == netcast$'\t'installed$'\t'v0.3.0* ]]
  [ -x "$HOME/.local/bin/netcast" ]
}

@test "install_tool: hamzip gets its command line and its window" {
  use_temp_home
  serve_fake_release v0.3.0
  fake_binary hamzip-v0.3.0-linux-aarch64
  fake_binary hamzip-gui-v0.3.0-linux-aarch64
  run --separate-stderr install_tool hamzip aarch64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == hamzip$'\t'installed* ]]
  [ -x "$HOME/.local/bin/hamzip" ]
  [ -x "$HOME/.local/bin/hamzip-gui" ]
}

@test "install_tool: the binary inside a verified tar.gz is installed" {
  use_temp_home
  serve_fake_release v0.4.0
  mkdir -p "$BATS_TEST_TMPDIR/pack/b2trace-v0.4.0-linux-armv7"
  printf '#!/bin/sh\necho b2trace\n' > "$BATS_TEST_TMPDIR/pack/b2trace-v0.4.0-linux-armv7/b2trace"
  tar -czf "$FAKE_RELEASE/b2trace-v0.4.0-linux-armv7.tar.gz" -C "$BATS_TEST_TMPDIR/pack" b2trace-v0.4.0-linux-armv7
  run --separate-stderr install_tool b2trace armv7 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == b2trace$'\t'installed$'\t'v0.4.0* ]]
  [ -x "$HOME/.local/bin/b2trace" ]
}

@test "install_tool: says so when another copy comes first on PATH" {
  use_temp_home
  serve_fake_release v0.3.0
  fake_binary netcast-v0.3.0-linux-x64
  mkdir -p "$BATS_TEST_TMPDIR/older"
  printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/older/netcast"
  chmod 755 "$BATS_TEST_TMPDIR/older/netcast"
  PATH="$BATS_TEST_TMPDIR/older:$PATH" run --separate-stderr install_tool netcast x86_64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == *"another copy comes first on PATH: $BATS_TEST_TMPDIR/older/netcast"* ]]
}

@test "install_tool: a wheel goes to pipx, verified, with no extras" {
  use_temp_home
  serve_fake_release v0.3.0
  printf wheel > "$FAKE_RELEASE/gossipmesh-0.3.0-py3-none-any.whl"
  have_pipx() { return 0; }
  pipx() { echo "$*" > "$BATS_TEST_TMPDIR/pipx.args"; }
  run --separate-stderr install_tool gossipmesh x86_64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == gossipmesh$'\t'installed* ]]
  [[ "$(cat "$BATS_TEST_TMPDIR/pipx.args")" == "install --force "*/gossipmesh-0.3.0-py3-none-any.whl ]]
}

@test "install_tool: undervoice gets its live extra and a PortAudio hint when the library is missing" {
  use_temp_home
  serve_fake_release v0.6.0
  printf wheel > "$FAKE_RELEASE/undervoice-0.6.0-py3-none-any.whl"
  have_pipx() { return 0; }
  have_portaudio() { return 1; }
  pipx() { echo "$*" > "$BATS_TEST_TMPDIR/pipx.args"; }
  run --separate-stderr install_tool undervoice aarch64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == undervoice$'\t'installed*libportaudio2* ]]
  [[ "$(cat "$BATS_TEST_TMPDIR/pipx.args")" == *"undervoice-0.6.0-py3-none-any.whl[live]" ]]
}

@test "install_tool: a pipx error is failed" {
  use_temp_home
  serve_fake_release v0.3.0
  printf wheel > "$FAKE_RELEASE/gossipmesh-0.3.0-py3-none-any.whl"
  have_pipx() { return 0; }
  pipx() { return 1; }
  run --separate-stderr install_tool gossipmesh x86_64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == gossipmesh$'\t'failed* ]]
}

@test "install_tool: a pipx tool in pipx's own bin folder is not called another copy" {
  use_temp_home
  serve_fake_release v0.3.0
  printf wheel > "$FAKE_RELEASE/gossipmesh-0.3.0-py3-none-any.whl"
  have_pipx() { return 0; }
  pipx() { :; }
  mkdir -p "$BATS_TEST_TMPDIR/pipxbin"
  printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/pipxbin/gossipmesh"
  chmod 755 "$BATS_TEST_TMPDIR/pipxbin/gossipmesh"
  PIPX_BIN_DIR="$BATS_TEST_TMPDIR/pipxbin" PATH="$BATS_TEST_TMPDIR/pipxbin:$PATH" \
    run --separate-stderr install_tool gossipmesh x86_64 0 "$BATS_TEST_TMPDIR"
  [[ "$output" == gossipmesh$'\t'installed* ]]
  [[ "$output" != *"another copy"* ]]
}

@test "main --list prints the eight tools, name first, without any lookup" {
  latest_tag() { echo "should not be called" >&2; return 1; }
  run main --list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 8 ]
  [[ "${lines[0]}" == "ofm "* ]]
}

@test "main: an unknown option fails" {
  run main --frobnicate
  [ "$status" -eq 1 ]
  [[ "$output" == *"--frobnicate"* ]]
}

@test "main: a typo in --only stops before any lookup" {
  latest_tag() { touch "$BATS_TEST_TMPDIR/looked-up"; echo v1.0.0; }
  run main --only ofn --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *ofn* ]]
  [ ! -e "$BATS_TEST_TMPDIR/looked-up" ]
}

@test "main: keeps going after one tool fails, then exits 1 naming it" {
  use_temp_home
  serve_fake_release v0.3.0
  fake_binary netcast-v0.3.0-linux-x64
  latest_tag() {
    if [ "$1" = Londopy/b2trace ]; then echo "timed out" >&2; return 1; fi
    echo v0.3.0
  }
  detect_arch() { echo x86_64; }
  run main --only b2trace,netcast --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"1 of 2 tools failed: b2trace"* ]]
  [ -x "$HOME/.local/bin/netcast" ]
}

@test "main --dry-run shows the files and installs nothing" {
  use_temp_home
  latest_tag() { echo v0.3.0; }
  fetch() { echo "should not download" >&2; return 1; }
  detect_arch() { echo x86_64; }
  run main --only netcast --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *netcast-v0.3.0-linux-x64* ]]
  [ ! -e "$HOME/.local/bin/netcast" ]
}

@test "main: with no terminal and no --yes it installs nothing and says why" {
  use_temp_home
  serve_fake_release v0.3.0
  fake_binary netcast-v0.3.0-linux-x64
  detect_arch() { echo x86_64; }
  HAM_RADIO_TOOLS_TTY=/nonexistent/tty run main --only netcast
  [ "$status" -eq 1 ]
  [[ "$output" == *"--yes"* ]]
  [ ! -e "$HOME/.local/bin/netcast" ]
}
