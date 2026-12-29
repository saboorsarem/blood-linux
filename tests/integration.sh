#!/usr/bin/env bash
# Shell integration tests for blood-linux.
# Usage: tests/integration.sh [path-to-binary]
set -euo pipefail

BIN="${1:-dist/blood-linux}"
if [ ! -x "$BIN" ]; then
  echo "integration: '$BIN' is not executable; build it first (blood build -o dist/blood-linux)" >&2
  exit 1
fi

pass=0
fail=0
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

check() {
  local name="$1" want="$2" got="$3"
  if [ "$want" = "$got" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s\n  want: %q\n  got:  %q\n' "$name" "$want" "$got" >&2
  fi
}

check_status() {
  local name="$1" want="$2" got="$3"
  if [ "$want" = "$got" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s\n  want status: %s\n  got status:  %s\n' "$name" "$want" "$got" >&2
  fi
}

mkdir -p "$work/dir"
printf 'alpha\n' > "$work/dir/a.txt"
printf 'beta'    > "$work/dir/b.txt"
printf 'hidden\n' > "$work/dir/.hidden"

check "version" "blood-linux 0.1.0" "$("$BIN" --version)"

help="$("$BIN" --help)"
case "$help" in
  *"bls [-l] [-a]"*) pass=$((pass + 1)) ;;
  *) fail=$((fail + 1)); echo "FAIL help text lacks the bls line" >&2 ;;
esac

set +e
"$BIN" bnope >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "unknown tool exits 2" 2 "$status"
check "unknown tool reports on stderr" "blood-linux: unknown tool 'bnope' (try 'blood-linux --help')" "$(cat "$work/err.txt")"

check "becho joins words" "hello world" "$("$BIN" becho hello world)"
check "becho -n prints the words" "a" "$("$BIN" becho -n a; printf '')"
newlines=$("$BIN" becho -n x | wc -l | tr -d ' ')
check "becho -n writes no newline" "0" "$newlines"

set +e
"$BIN" btrue; status_true=$?
"$BIN" bfalse; status_false=$?
set -e
check_status "btrue exits 0" 0 "$status_true"
check_status "bfalse exits 1" 1 "$status_false"

check "bcat prints a file" "alpha" "$("$BIN" bcat "$work/dir/a.txt")"
check "bcat prints several files" "alphabeta" "$("$BIN" bcat "$work/dir/a.txt" "$work/dir/b.txt" | tr -d '\n')"

set +e
"$BIN" bcat "$work/missing.txt" >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bcat missing file exits 1" 1 "$status"
check "bcat missing file message" "bcat: $work/missing.txt: cannot read" "$(cat "$work/err.txt")"

check "bls lists sorted" "$(printf 'a.txt\nb.txt')" "$("$BIN" bls "$work/dir")"
check "bls -a shows dot files" "$(printf '.hidden\na.txt\nb.txt')" "$("$BIN" bls -a "$work/dir")"
long="$("$BIN" bls -la "$work/dir")"
case "$long" in
  *"-rw"*a.txt*) pass=$((pass + 1)) ;;
  *) fail=$((fail + 1)); echo "FAIL bls -l line lacks a mode and name: $long" >&2 ;;
esac
check "bls names a file operand" "$work/dir/a.txt" "$("$BIN" bls "$work/dir/a.txt")"

stat_out="$("$BIN" bstat "$work/dir/a.txt")"
case "$stat_out" in
  *"file: $work/dir/a.txt"*) pass=$((pass + 1)) ;;
  *) fail=$((fail + 1)); echo "FAIL bstat lacks the file line: $stat_out" >&2 ;;
esac
case "$stat_out" in
  *"kind: file"*"size: 6"*"mode: 0"*"mtime: "*) pass=$((pass + 1)) ;;
  *) fail=$((fail + 1)); echo "FAIL bstat fields: $stat_out" >&2 ;;
esac

check "benv filters by name" "BLOOD_LINUX_TEST=ok" "$(BLOOD_LINUX_TEST=ok "$BIN" benv BLOOD_LINUX_TEST)"
check "benv prints nothing for an unset name" "" "$("$BIN" benv BLOOD_LINUX_UNSET)"

check "buname -s is Linux on Linux" "Linux" "$("$BIN" buname -s)"
check "buname -r is non-empty" "0" "$([ -n "$("$BIN" buname -r)" ] && echo 0 || echo 1)"
check "buname -m names the machine" "0" "$(case "$("$BIN" buname -m)" in x86_64|aarch64) echo 0 ;; *) echo 1 ;; esac)"
check "buname -a prints every field" "0" "$([ -n "$("$BIN" buname -a)" ] && echo 0 || echo 1)"

start=$(date +%s)
"$BIN" bsleep 1
elapsed=$(( $(date +%s) - start ))
if [ "$elapsed" -ge 1 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL bsleep 1 returned before a second passed" >&2; fi

set +e
"$BIN" bsleep soon >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bsleep rejects a bad duration" 2 "$status"
check "bsleep bad duration message" "bsleep: 'soon': not a whole number of seconds" "$(cat "$work/err.txt")"

printf 'integration: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
