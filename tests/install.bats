setup() {
  export HAM_RADIO_TOOLS_SOURCED=1
  source "$BATS_TEST_DIRNAME/../install.sh"
  # the script turns these on for itself; bats needs them off between assertions
  set +eu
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
