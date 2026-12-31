#!/usr/bin/env bash
# Shell integration tests for blood-linux.
# Usage: tests/integration.sh [path-to-binary]
set -euo pipefail

BIN="${1:-dist/blood-linux}"
if [ ! -x "$BIN" ]; then
  echo "integration: '$BIN' is not executable; build it first (blood build -o dist/blood-linux)" >&2
  exit 1
fi
BIN="$(cd "$(dirname "$BIN")" && pwd)/$(basename "$BIN")"

pass=0
fail=0
work="$(mktemp -d)"
trap 'chmod -R u+rwx "$work" 2>/dev/null || true; rm -rf "$work"' EXIT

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

contains() {
  local name="$1" needle="$2" haystack="$3"
  case "$haystack" in
    *"$needle"*) pass=$((pass + 1)) ;;
    *) fail=$((fail + 1)); printf 'FAIL %s\n  missing: %q\n  in:      %q\n' "$name" "$needle" "$haystack" >&2 ;;
  esac
}

lacks() {
  local name="$1" needle="$2" haystack="$3"
  case "$haystack" in
    *"$needle"*) fail=$((fail + 1)); printf 'FAIL %s\n  unexpected: %q\n' "$name" "$needle" >&2 ;;
    *) pass=$((pass + 1)) ;;
  esac
}

mkdir -p "$work/dir/sub"
printf 'alpha\n' > "$work/dir/a.txt"
printf 'beta'     > "$work/dir/b.txt"
printf 'hidden\n' > "$work/dir/.hidden"
printf 'inner\n'  > "$work/dir/sub/inner.txt"
head -c 1536 /dev/zero | tr '\0' 'x' > "$work/dir/big.txt"
chmod 644 "$work/dir/a.txt"

# --- global ------------------------------------------------------------------
check "version" "blood-linux 0.1.0" "$("$BIN" --version)"
check "version via -v" "blood-linux 0.1.0" "$("$BIN" -v)"

help="$("$BIN" --help)"
contains "help lists bls" "bls [-lahiFdRrSt]" "$help"
contains "help lists per-tool help" "<tool> --help" "$help"

check "tool help for becho" "usage: blood-linux becho [-n] [text...]" "$("$BIN" becho --help | head -1)"
check "tool help for bls" "usage: blood-linux bls [-l] [-a] [-h] [-i] [-d] [-F] [-R] [-t|-S|-r] [--sort=name|time|size] [--color[=auto|never|always]] [path...]" "$("$BIN" bls --help | head -1)"
contains "bls help explains -R" "recurse into subdirectories" "$("$BIN" bls --help)"
check "tool help for bcat" "usage: blood-linux bcat [file...]   (no file reads standard input)" "$("$BIN" bcat --help | head -1)"

set +e
"$BIN" bnope >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "unknown tool exits 2" 2 "$status"
check "unknown tool reports on stderr" "blood-linux: unknown tool 'bnope' (try 'blood-linux --help')" "$(cat "$work/err.txt")"

# --- becho -------------------------------------------------------------------
check "becho joins words" "hello world" "$("$BIN" becho hello world)"
check "becho -n prints the words" "a" "$("$BIN" becho -n a; printf '')"
newlines=$("$BIN" becho -n x | wc -l | tr -d ' ')
check "becho -n writes no newline" "0" "$newlines"
check "becho prints a dollar sign verbatim" '$HOME' "$("$BIN" becho '$HOME')"
export BLOOD_TEST_VAR=value-of-var
check "becho passes what the shell expanded" "value-of-var" "$("$BIN" becho "$BLOOD_TEST_VAR")"

# --- btrue / bfalse ----------------------------------------------------------
set +e
"$BIN" btrue; status_true=$?
"$BIN" bfalse; status_false=$?
set -e
check_status "btrue exits 0" 0 "$status_true"
check_status "bfalse exits 1" 1 "$status_false"

# --- bcat --------------------------------------------------------------------
check "bcat prints a file" "alpha" "$("$BIN" bcat "$work/dir/a.txt")"
check "bcat prints several files" "alphabeta" "$("$BIN" bcat "$work/dir/a.txt" "$work/dir/b.txt" | tr -d '\n')"
check "bcat copies standard input with no file" "piped" "$(printf 'piped\n' | "$BIN" bcat)"
check "bcat copies standard input through a dash" "alphab" "$(printf 'b' | "$BIN" bcat "$work/dir/a.txt" - | tr -d '\n')"
check "bcat with empty standard input prints nothing" "" "$(printf '' | "$BIN" bcat)"

set +e
"$BIN" bcat "$work/missing.txt" >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bcat missing file exits 1" 1 "$status"
check "bcat missing file message" "bcat: cannot read '$work/missing.txt'" "$(cat "$work/err.txt")"

if [ "$(id -u)" != "0" ]; then
  mkdir -p "$work/perm"
  printf 'secret\n' > "$work/perm/locked.txt"
  chmod 000 "$work/perm/locked.txt"
  set +e
  "$BIN" bcat "$work/perm/locked.txt" >/dev/null 2>"$work/err.txt"
  status=$?
  set -e
  chmod 644 "$work/perm/locked.txt"
  check_status "bcat permission denied exits 1" 1 "$status"
  check "bcat permission denied message" "bcat: cannot read '$work/perm/locked.txt'" "$(cat "$work/err.txt")"
fi

# --- bls ---------------------------------------------------------------------
check "bls lists sorted" "$(printf 'a.txt\nb.txt\nbig.txt\nsub')" "$("$BIN" bls "$work/dir")"
check "bls -a shows dot files plus . and .." "$(printf '.\n..\n.hidden\na.txt\nb.txt\nbig.txt\nsub')" "$("$BIN" bls -a "$work/dir")"
plain="$("$BIN" bls -la "$work/dir")"
contains "bls -l shows a mode and a name" "-rw" "$plain"
contains "bls -l shows a raw byte size" "1536" "$plain"
lacks "bls -l has no escapes without --color" $'\033' "$plain"

human="$("$BIN" bls -lh "$work/dir")"
contains "bls -lh shows a human size" "1.5 KiB" "$human"

recursive="$("$BIN" bls -R "$work/dir")"
contains "bls -R prints the subdirectory header" "$work/dir/sub:" "$recursive"
contains "bls -R prints the nested file" "inner.txt" "$recursive"

colored="$("$BIN" bls --color "$work/dir")"
contains "bls --color paints directories blue" $'\033[34msub\033[0m' "$colored"
plain_color="$("$BIN" bls --color=never "$work/dir")"
lacks "bls --color=never stays plain" $'\033' "$plain_color"
auto_color="$("$BIN" bls --color=auto "$work/dir")"
lacks "bls --color=auto stays plain on a pipe" $'\033' "$auto_color"

check "bls names a file operand" "$work/dir/a.txt" "$("$BIN" bls "$work/dir/a.txt")"
check "bls names every file operand" "$(printf '%s

%s' "$work/dir/a.txt" "$work/dir/b.txt")" "$("$BIN" bls "$work/dir/a.txt" "$work/dir/b.txt")"

set +e
"$BIN" bls "$work/nope" >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bls missing path exits 1" 1 "$status"
check "bls missing path message" "bls: cannot access '$work/nope'" "$(cat "$work/err.txt")"

if [ "$(id -u)" != "0" ]; then
  mkdir -p "$work/closed"
  chmod 000 "$work/closed"
  set +e
  "$BIN" bls "$work/closed" >/dev/null 2>"$work/err.txt"
  status=$?
  set -e
  chmod 755 "$work/closed"
  check_status "bls on an unreadable directory exits 1" 1 "$status"
  check "bls unreadable directory message" "bls: cannot read '$work/closed'" "$(cat "$work/err.txt")"
fi

# --- bstat -------------------------------------------------------------------
stat_out="$("$BIN" bstat "$work/dir/a.txt")"
contains "bstat names the file" "file: $work/dir/a.txt" "$stat_out"
contains "bstat shows kind" "kind: file" "$stat_out"
contains "bstat shows size" "size: 6" "$stat_out"
contains "bstat shows the octal mode" "mode: 0644 (-rw-r--r--)" "$stat_out"
contains "bstat shows an inode" "inode: " "$stat_out"
contains "bstat shows the link count" "links: 1" "$stat_out"
contains "bstat shows the device" "device: " "$stat_out"
contains "bstat shows mtime" "mtime: " "$stat_out"
contains "bstat shows ctime" "ctime: " "$stat_out"

dir_stat="$("$BIN" bstat "$work/dir")"
contains "bstat names a directory kind" "kind: directory" "$dir_stat"

set +e
"$BIN" bstat "$work/missing" >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bstat missing file exits 1" 1 "$status"
check "bstat missing file message" "bstat: cannot stat '$work/missing'" "$(cat "$work/err.txt")"

# --- benv --------------------------------------------------------------------
check "benv filters by name" "BLOOD_LINUX_TEST=ok" "$(BLOOD_LINUX_TEST=ok "$BIN" benv BLOOD_LINUX_TEST)"
contains "benv prints the whole environment" "PATH=" "$("$BIN" benv)"
set +e
"$BIN" benv BLOOD_LINUX_UNSET >/dev/null 2>&1
status=$?
set -e
check_status "benv exits 1 for an unset name" 1 "$status"
check "benv prints nothing for an unset name" "" "$("$BIN" benv BLOOD_LINUX_UNSET || true)"

# --- buname ------------------------------------------------------------------
check "buname -s is Linux on Linux" "Linux" "$("$BIN" buname -s)"
check "buname -r is non-empty" "0" "$([ -n "$("$BIN" buname -r)" ] && echo 0 || echo 1)"
check "buname -n is non-empty" "0" "$([ -n "$("$BIN" buname -n)" ] && echo 0 || echo 1)"
check "buname -m names the machine" "0" "$(case "$("$BIN" buname -m)" in x86_64|aarch64) echo 0 ;; *) echo 1 ;; esac)"
check "buname -v is non-empty" "0" "$([ -n "$("$BIN" buname -v)" ] && echo 0 || echo 1)"
check "buname -a prints every field" "0" "$([ -n "$("$BIN" buname -a)" ] && echo 0 || echo 1)"
contains "buname -a starts with the kernel name" "Linux " "$("$BIN" buname -a)"

# --- bsleep ------------------------------------------------------------------
"$BIN" bsleep 0
start=$(date +%s%N)
"$BIN" bsleep 0.25
end=$(date +%s%N)
elapsed_ms=$(( (end - start) / 1000000 ))
if [ "$elapsed_ms" -ge 200 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL bsleep 0.25 returned after ${elapsed_ms}ms" >&2; fi

start=$(date +%s%N)
"$BIN" bsleep 300ms
end=$(date +%s%N)
elapsed_ms=$(( (end - start) / 1000000 ))
if [ "$elapsed_ms" -ge 250 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL bsleep 300ms returned after ${elapsed_ms}ms" >&2; fi

start=$(date +%s%N)
"$BIN" bsleep 0.2s
end=$(date +%s%N)
elapsed_ms=$(( (end - start) / 1000000 ))
if [ "$elapsed_ms" -ge 150 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL bsleep 0.2s returned after ${elapsed_ms}ms" >&2; fi

for bad in 5w 1S 1h30m ms -1s 1.2.3; do
  set +e
  "$BIN" bsleep "$bad" >/dev/null 2>"$work/err.txt"
  status=$?
  set -e
  check_status "bsleep rejects '$bad'" 2 "$status"
  check "bsleep message for '$bad'" "bsleep: '$bad': not a number of seconds" "$(cat "$work/err.txt")"
done
set +e
"$BIN" bsleep 1ms
status=$?
set -e
check_status "bsleep accepts a millisecond suffix" 0 "$status"

set +e
"$BIN" bsleep soon >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bsleep rejects a bad duration" 2 "$status"
check "bsleep bad duration message" "bsleep: 'soon': not a number of seconds" "$(cat "$work/err.txt")"
set +e
"$BIN" bsleep >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bsleep without a duration exits 2" 2 "$status"
check "bsleep usage message" "usage: blood-linux bsleep <seconds>" "$(cat "$work/err.txt")"

# --- symlinks ----------------------------------------------------------------
mkdir -p "$work/links/sub"
printf 'alpha\n' > "$work/links/a.txt"
printf 'inner\n' > "$work/links/sub/inner.txt"
ln -s a.txt "$work/links/link"
ln -s /nowhere-at-all "$work/links/broken"
ln -s . "$work/links/loop"
ln -s sub "$work/links/subdir-link"

contains "bls -l shows a symlink target" "link -> a.txt" "$("$BIN" bls -l "$work/links")"
contains "bls -l marks a broken symlink" "broken -> /nowhere-at-all (broken)" "$("$BIN" bls -l "$work/links")"
check "bls lists symlinks alongside files" "$(printf 'a.txt\nbroken\nlink\nloop\nsub\nsubdir-link')" "$("$BIN" bls "$work/links")"
check "bls -R terminates with a link loop" "ok" "$(timeout 10 "$BIN" bls -R "$work/links" >/dev/null && echo ok || echo fail)"
recursive_links="$(timeout 10 "$BIN" bls -R "$work/links")"
contains "bls -R lists the real subdirectory" "$work/links/sub:" "$recursive_links"
contains "bls -R lists the nested file" "inner.txt" "$recursive_links"
recursive_lines=$(printf '%s\n' "$recursive_links" | wc -l | tr -d ' ')
check "bls -R stays out of the linked directory" "9" "$recursive_lines"

link_stat="$("$BIN" bstat "$work/links/link")"
contains "bstat reports a symlink as itself" "kind: symlink" "$link_stat"
contains "bstat names the link target" "target: a.txt" "$link_stat"
broken_stat="$("$BIN" bstat "$work/links/broken")"
contains "bstat marks a missing target" "target: /nowhere-at-all (missing)" "$broken_stat"
check "bstat on a broken symlink exits 0" "0" "$("$BIN" bstat "$work/links/broken" >/dev/null; echo $?)"

# --- relative paths and end of flags -----------------------------------------
check "bls accepts a relative path" "$("$BIN" bls "$work/dir")" "$(cd "$work" && "$BIN" bls dir)"
check "bls accepts a relative file" "a.txt" "$(cd "$work/dir" && "$BIN" bls a.txt)"
set +e
"$BIN" bls -- -l >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bls -- treats a flag-looking name as a path" 1 "$status"
check "bls -- error message" "bls: cannot access '-l'" "$(cat "$work/err.txt")"

# --- inode column, sort keys and colour precedence ---------------------------
inode_line=$("$BIN" bls -li "$work/dir/a.txt")
case "$inode_line" in
  *" -rw-r--r-- "*a.txt*) pass=$((pass + 1)) ;;
  *) fail=$((fail + 1)); echo "FAIL bls -li lacks an inode column: $inode_line" >&2 ;;
esac
inode_number=$(printf '%s' "$inode_line" | awk '{print $1}')
case "$inode_number" in
  ''|*[!0-9]*) fail=$((fail + 1)); echo "FAIL bls -li first column is not a number: $inode_line" >&2 ;;
  *) pass=$((pass + 1)) ;;
esac

mkdir -p "$work/sort"
printf 'aaa'  > "$work/sort/a.txt"
printf 'bbbb' > "$work/sort/b.txt"
printf 'c'    > "$work/sort/c.txt"
touch -d '2020-01-01 00:00:00Z' "$work/sort/a.txt"
touch -d '2021-01-01 00:00:00Z' "$work/sort/b.txt"
touch -d '2022-01-01 00:00:00Z' "$work/sort/c.txt"
check "bls -S sorts by size, largest first" "$(printf 'b.txt\na.txt\nc.txt')" "$("$BIN" bls -S "$work/sort")"
check "bls -Sr sorts by size, smallest first" "$(printf 'c.txt\na.txt\nb.txt')" "$("$BIN" bls -Sr "$work/sort")"
check "bls -t sorts by mtime, newest first" "$(printf 'c.txt\nb.txt\na.txt')" "$("$BIN" bls -t "$work/sort")"
check "bls -tr sorts by mtime, oldest first" "$(printf 'a.txt\nb.txt\nc.txt')" "$("$BIN" bls -tr "$work/sort")"
check "bls --sort=size matches -S" "$("$BIN" bls -S "$work/sort")" "$("$BIN" bls --sort=size "$work/sort")"
check "bls -r reverses name order" "$(printf 'c.txt\nb.txt\na.txt')" "$("$BIN" bls -r "$work/sort")"

forced_color=$(FORCE_COLOR=1 "$BIN" bls --color=auto "$work/dir")
contains "FORCE_COLOR paints a pipe" $'\033[34msub\033[0m' "$forced_color"
no_color_wins=$(NO_COLOR=1 FORCE_COLOR=1 "$BIN" bls --color=auto "$work/dir")
lacks "NO_COLOR wins over FORCE_COLOR" $'\033' "$no_color_wins"
never_wins=$(FORCE_COLOR=1 "$BIN" bls --color=never "$work/dir")
lacks "--color=never beats FORCE_COLOR" $'\033' "$never_wins"
always_color=$(NO_COLOR=1 "$BIN" bls --color "$work/dir")
contains "--color=always beats NO_COLOR" $'\033[34msub\033[0m' "$always_color"

# --- large files and early-closed output -------------------------------------
head -c 3000000 /dev/zero | tr '\0' 'z' > "$work/big.bin"
set +e
"$BIN" bcat "$work/big.bin" | cmp -s - "$work/big.bin"
status=$?
set -e
check_status "bcat streams a 3 MB file byte for byte" 0 "$status"
set +e
"$BIN" bcat "$work/big.bin" 2>"$work/err.txt" | head -c 16 >/dev/null
status=$?
set -e
case "$status" in
  0|141) pass=$((pass + 1)) ;;
  *) fail=$((fail + 1)); echo "FAIL bcat against an early-closed reader exited $status (want 0 or 141)" >&2 ;;
esac
check "bcat prints no error against an early-closed reader" "" "$(cat "$work/err.txt")"

# --- bwc ---------------------------------------------------------------------
printf 'one two\nthree\n' > "$work/wc.txt"
check "bwc counts a file" "2 3 14" "$("$BIN" bwc "$work/wc.txt" | awk '{print $1, $2, $3}')"
check "bwc -l counts lines only" "2" "$("$BIN" bwc -l "$work/wc.txt" | awk '{print $1}')"
check "bwc -c counts bytes only" "14" "$("$BIN" bwc -c "$work/wc.txt" | awk '{print $1}')"
check "bwc -lw counts lines and words" "2 3" "$("$BIN" bwc -lw "$work/wc.txt" | awk '{print $1, $2}')"
check "bwc counts standard input" "2 3 14" "$(printf 'one two\nthree\n' | "$BIN" bwc | awk '{print $1, $2, $3}')"
check "bwc prints a total for several files" "4" "$("$BIN" bwc "$work/wc.txt" "$work/wc.txt" | tail -1 | awk '{print $1}')"
set +e
"$BIN" bwc "$work/missing.txt" >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bwc missing file exits 1" 1 "$status"
check "bwc missing file message" "bwc: cannot read '$work/missing.txt'" "$(cat "$work/err.txt")"

# --- bhead / btail -----------------------------------------------------------
printf 'l1\nl2\nl3\nl4\n' > "$work/lines.txt"
check "bhead prints the first two lines" "$(printf 'l1\nl2')" "$("$BIN" bhead -n 2 "$work/lines.txt")"
check "bhead defaults to ten lines" "4" "$("$BIN" bhead "$work/lines.txt" | wc -l | tr -d ' ')"
check "bhead reads standard input" "l1" "$(printf 'l1\nl2\n' | "$BIN" bhead -n1)"
check "btail prints the last line" "l4" "$("$BIN" btail -n 1 "$work/lines.txt")"
check "btail prints the last two lines" "$(printf 'l3\nl4')" "$("$BIN" btail -n 2 "$work/lines.txt")"
check "btail reads standard input" "b" "$(printf 'a\nb\n' | "$BIN" btail --lines=1 -)"
set +e
"$BIN" bhead -x >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bhead rejects an unknown flag" 2 "$status"
check "bhead usage message" "usage: blood-linux bhead [-n N] [-c N] [-qvz] [file]..." "$(cat "$work/err.txt")"
set +e
"$BIN" btail "$work/missing.txt" >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "btail missing file exits 1" 1 "$status"
check "btail missing file message" "btail: cannot read '$work/missing.txt'" "$(cat "$work/err.txt")"

# --- bmkdir / brmdir ---------------------------------------------------------
"$BIN" bmkdir "$work/made"
check_status "bmkdir creates a directory" 0 "$([ -d "$work/made" ] && echo 0 || echo 1)"
set +e
"$BIN" bmkdir "$work/made" 2>"$work/err.txt"
status=$?
set -e
check_status "bmkdir on an existing path exits 1" 1 "$status"
check "bmkdir existing path message" "bmkdir: cannot create directory '$work/made'" "$(cat "$work/err.txt")"
"$BIN" bmkdir -p "$work/deep/er/still"
check_status "bmkdir -p makes parents" 0 "$([ -d "$work/deep/er/still" ] && echo 0 || echo 1)"
"$BIN" brmdir "$work/deep/er/still"
check_status "brmdir removes an empty directory" 0 "$([ -d "$work/deep/er/still" ] && echo 1 || echo 0)"
set +e
"$BIN" brmdir "$work/deep" 2>"$work/err.txt"
status=$?
set -e
check_status "brmdir on a non-empty directory exits 1" 1 "$status"
check "brmdir non-empty message" "brmdir: cannot remove '$work/deep'" "$(cat "$work/err.txt")"
set +e
"$BIN" brmdir "$work/wc.txt" 2>"$work/err.txt"
status=$?
set -e
check_status "brmdir on a file exits 1" 1 "$status"
check "brmdir file message" "brmdir: not a directory '$work/wc.txt'" "$(cat "$work/err.txt")"
set +e
"$BIN" bmkdir >/dev/null 2>"$work/err.txt"
status=$?
set -e
check_status "bmkdir without an operand exits 2" 2 "$status"

# --- btouch ------------------------------------------------------------------
"$BIN" btouch "$work/touched.txt"
check_status "btouch creates a file" 0 "$([ -f "$work/touched.txt" ] && echo 0 || echo 1)"
touch -d '2000-01-01 00:00:00Z' "$work/touched.txt"
"$BIN" btouch "$work/touched.txt"
check_status "btouch updates mtime" 0 "$([ "$(date -r "$work/touched.txt" +%Y)" -ge 2026 ] && echo 0 || echo 1)"
set +e
"$BIN" btouch "$work/no/such/dir/f.txt" 2>"$work/err.txt"
status=$?
set -e
check_status "btouch on a missing directory exits 1" 1 "$status"
check "btouch error message" "btouch: cannot touch '$work/no/such/dir/f.txt'" "$(cat "$work/err.txt")"

# --- brm ---------------------------------------------------------------------
printf 'bye\n' > "$work/bye.txt"
"$BIN" brm "$work/bye.txt"
check_status "brm removes a file" 0 "$([ -e "$work/bye.txt" ] && echo 1 || echo 0)"
set +e
"$BIN" brm "$work/bye.txt" 2>"$work/err.txt"
status=$?
set -e
check_status "brm on a missing file exits 1" 1 "$status"
check "brm missing file message" "brm: cannot remove '$work/bye.txt': no such file or directory" "$(cat "$work/err.txt")"
set +e
"$BIN" brm -f "$work/bye.txt"
status=$?
set -e
check_status "brm -f ignores a missing file" 0 "$status"
mkdir -p "$work/rmtree/sub" && printf x > "$work/rmtree/sub/f.txt"
set +e
"$BIN" brm "$work/rmtree" 2>"$work/err.txt"
status=$?
set -e
check_status "brm on a directory without -r exits 1" 1 "$status"
check "brm directory message" "brm: cannot remove '$work/rmtree': is a directory" "$(cat "$work/err.txt")"
"$BIN" brm -r "$work/rmtree"
check_status "brm -r removes a tree" 0 "$([ -e "$work/rmtree" ] && echo 1 || echo 0)"
printf 'a\n' > "$work/ask-y.txt"; printf 'b\n' > "$work/ask-n.txt"
printf 'y\n' | "$BIN" brm -i "$work/ask-y.txt" 2>/dev/null
check_status "brm -i removes on yes" 0 "$([ -e "$work/ask-y.txt" ] && echo 1 || echo 0)"
printf 'n\n' | "$BIN" brm -i "$work/ask-n.txt" 2>/dev/null
check_status "brm -i keeps the file on no" 0 "$([ -e "$work/ask-n.txt" ] && echo 0 || echo 1)"
set +e
"$BIN" brm >/dev/null 2>&1
status=$?
set -e
check_status "brm without an operand exits 2" 2 "$status"

# --- bls -d and -F -----------------------------------------------------------
check "bls -d names a directory itself" "$work/dir" "$("$BIN" bls -d "$work/dir")"
classify_out=$("$BIN" bls -F "$work/links")
contains "bls -F marks directories" "sub/" "$classify_out"
contains "bls -F marks symlinks" "link@" "$classify_out"
check "bls -Fl shows a marked link with its target" "link@ -> a.txt" "$("$BIN" bls -Fl "$work/links" | awk '$4 == "link@" {print $4, $5, $6}')"
check "bls -Fd marks the directory itself" "$work/dir/" "$("$BIN" bls -Fd "$work/dir")"

# --- bdirname and bbasename --------------------------------------------------
check "bdirname drops the last component" "a" "$("$BIN" bdirname a/b)"
check "bdirname of a bare name is dot" "." "$("$BIN" bdirname name)"
check "bdirname of a root path is root" "/" "$("$BIN" bdirname /a)"
check "bdirname ignores a trailing slash" "a" "$("$BIN" bdirname a/b/)"
check "bdirname prints one line per path" $'a\n.' "$("$BIN" bdirname a/b name)"
check "bbasename keeps the last component" "b" "$("$BIN" bbasename a/b)"
check "bbasename of root is root" "/" "$("$BIN" bbasename /)"
check "bbasename ignores a trailing slash" "b" "$("$BIN" bbasename /a/b/)"
check "bbasename prints one line per path" $'b\nd' "$("$BIN" bbasename a/b c/d)"
set +e
"$BIN" bdirname 2>"$work/err.txt"; status=$?
set -e
check_status "bdirname without an operand exits 2" 2 "$status"
check "bdirname usage message" "usage: blood-linux bdirname <path>..." "$(cat "$work/err.txt")"
set +e
"$BIN" bbasename 2>"$work/err.txt"; status=$?
set -e
check_status "bbasename without an operand exits 2" 2 "$status"

# --- bcp ---------------------------------------------------------------------
printf 'copy me\n' > "$work/copy-src.txt"
"$BIN" bcp "$work/copy-src.txt" "$work/copy-dst.txt"
check "bcp copies a file" "copy me" "$(cat "$work/copy-dst.txt")"
"$BIN" bcp "$work/copy-src.txt" "$work/copy-dst.txt"
check "bcp overwrites an existing file" "copy me" "$(cat "$work/copy-dst.txt")"
mkdir -p "$work/copy-into"
"$BIN" bcp "$work/copy-src.txt" "$work/copy-into"
check "bcp into a directory keeps the source name" "copy me" "$(cat "$work/copy-into/copy-src.txt")"
"$BIN" bcp -r "$work/dir" "$work/copy-tree"
check "bcp -r copies a directory tree" "inner" "$(cat "$work/copy-tree/sub/inner.txt")"
contains "bcp -r lists help for -r" "copy a directory tree" "$("$BIN" bcp --help)"
set +e
"$BIN" bcp "$work/dir" "$work/copy-again" 2>"$work/err.txt"; status=$?
set -e
check_status "bcp on a directory without -r exits 1" 1 "$status"
check "bcp directory message" "bcp: cannot copy '$work/dir': is a directory (use -r)" "$(cat "$work/err.txt")"
set +e
"$BIN" bcp -r "$work/dir" "$work/dir/sub" 2>"$work/err.txt"; status=$?
set -e
check_status "bcp -r into itself exits 1" 1 "$status"
check "bcp into itself message" "bcp: cannot copy '$work/dir' into itself ('$work/dir/sub/dir')" "$(cat "$work/err.txt")"
check_status "bcp -r into itself created nothing" 0 "$([ -e "$work/dir/sub/dir" ] && echo 1 || echo 0)"
set +e
"$BIN" bcp "$work/nowhere.txt" "$work/x.txt" 2>"$work/err.txt"; status=$?
set -e
check_status "bcp on a missing source exits 1" 1 "$status"
check "bcp missing source message" "bcp: cannot copy '$work/nowhere.txt': no such file or directory" "$(cat "$work/err.txt")"
set +e
"$BIN" bcp -q "$work/copy-src.txt" "$work/x.txt" 2>"$work/err.txt"; status=$?
set -e
check_status "bcp on an unknown flag exits 2" 2 "$status"
check "bcp unknown flag message" "bcp: unknown flag '-q'" "$(cat "$work/err.txt")"
set +e
"$BIN" bcp "$work/copy-src.txt" 2>/dev/null; status=$?
set -e
check_status "bcp without a destination exits 2" 2 "$status"

# --- bmv ---------------------------------------------------------------------
printf 'move me\n' > "$work/mv-src.txt"
"$BIN" bmv "$work/mv-src.txt" "$work/mv-dst.txt"
check "bmv renames a file" "move me" "$(cat "$work/mv-dst.txt")"
check_status "bmv leaves the old name gone" 0 "$([ -e "$work/mv-src.txt" ] && echo 1 || echo 0)"
mkdir -p "$work/mv-into"
"$BIN" bmv "$work/mv-dst.txt" "$work/mv-into"
check "bmv into a directory keeps the source name" "move me" "$(cat "$work/mv-into/mv-dst.txt")"
set +e
"$BIN" bmv "$work/nowhere.txt" "$work/y.txt" 2>"$work/err.txt"; status=$?
set -e
check_status "bmv on a missing source exits 1" 1 "$status"
check "bmv missing source message" "bmv: cannot move '$work/nowhere.txt': no such file or directory" "$(cat "$work/err.txt")"
set +e
"$BIN" bmv -q "$work/mv-into/mv-dst.txt" "$work/y.txt" 2>"$work/err.txt"; status=$?
set -e
check_status "bmv on an unknown flag exits 2" 2 "$status"
check "bmv unknown flag message" "bmv: unknown flag '-q'" "$(cat "$work/err.txt")"
set +e
"$BIN" bmv 2>/dev/null; status=$?
set -e
check_status "bmv without operands exits 2" 2 "$status"
contains "help lists bcp" "bcp [-rinv] <src> <dst>" "$("$BIN" --help)"
contains "help lists bmv" "bmv [-inv] <src> <dst>" "$("$BIN" --help)"
contains "help lists bdirname" "bdirname <path>..." "$("$BIN" --help)"
contains "help lists bbasename" "bbasename <path>..." "$("$BIN" --help)"
"$BIN" bdirname --help >/dev/null
"$BIN" bbasename --help >/dev/null
"$BIN" bmv --help >/dev/null

# --- bhead / btail stream and slice by bytes ---------------------------------
seq 1 200000 > "$work/big.txt"
check "bhead -n 3 of a 200000-line file" $'1\n2\n3' "$("$BIN" bhead -n 3 "$work/big.txt")"
check "btail -n 3 of a 200000-line file" $'199998\n199999\n200000' "$("$BIN" btail -n 3 "$work/big.txt")"
check "bhead -n 50000 counts every line" "50000" "$("$BIN" bhead -n 50000 "$work/big.txt" | wc -l | tr -d ' ')"
check "bhead of a huge count copies the whole file" "$("$BIN" bcat "$work/big.txt" | wc -c | tr -d ' ')" "$("$BIN" bhead -n 1000000 "$work/big.txt" | wc -c | tr -d ' ')"
printf 'abcdef' > "$work/letters.txt"
check "bhead -c takes the first bytes" "abc" "$("$BIN" bhead -c 3 "$work/letters.txt")"
check "bhead -cN form works" "ab" "$("$BIN" bhead -c2 "$work/letters.txt")"
check "btail -c takes the last bytes" "def" "$("$BIN" btail -c 3 "$work/letters.txt")"
check "bhead -c past the end of a file" "abcdef" "$("$BIN" bhead -c 99 "$work/letters.txt")"
check "btail --bytes=0 prints nothing" "" "$("$BIN" btail --bytes=0 "$work/big.txt")"
check "bhead -c from standard input" "abc" "$(printf 'abcdef' | "$BIN" bhead -c 3)"
check "btail -c from standard input" "def" "$(printf 'abcdef' | "$BIN" btail -c 3)"
endless=$(yes 2>/dev/null | timeout 10 "$BIN" bhead -n 1 || true)
check "bhead stops an endless source at the limit" "y" "$endless"
endless_bytes=$(yes 2>/dev/null | timeout 10 "$BIN" bhead -c 2 || true)
check "bhead -c stops an endless source" "y" "$endless_bytes"
contains "bhead --help mentions -c" "-c N  print the first N bytes" "$("$BIN" bhead --help)"
contains "btail --help mentions -c" "-c N  print the last N bytes" "$("$BIN" btail --help)"
set +e
"$BIN" bhead -c >/dev/null 2>"$work/err.txt"; status=$?
set -e
check_status "bhead -c without a number exits 2" 2 "$status"
check "bhead -c usage message" "usage: blood-linux bhead [-n N] [-c N] [-qvz] [file]..." "$(cat "$work/err.txt")"

# --- argv[0] dispatch --------------------------------------------------------
mkdir -p "$work/bin"
ln -sf "$BIN" "$work/bin/bls"
ln -sf "$BIN" "$work/bin/bcat"
ln -sf "$BIN" "$work/bin/btrue"
ln -sf "$BIN" "$work/bin/bfalse"
ln -sf "$BIN" "$work/bin/blood-linux"
check "a bls link lists a directory" "$("$BIN" bls "$work/dir" | sort)" "$("$work/bin/bls" "$work/dir" | sort)"
check "a bcat link prints a file" "$("$BIN" bcat "$work/dir/a.txt")" "$("$work/bin/bcat" "$work/dir/a.txt")"
check "a bls link answers --help with its own usage" "usage: blood-linux bls" "$("$work/bin/bls" --help | head -1 | cut -c1-22)"
"$work/bin/btrue"
check_status "a btrue link exits 0" 0 "$?"
set +e
"$work/bin/bfalse"
status=$?
set -e
check_status "a bfalse link exits 1" 1 "$status"
check "the binary's own name still takes a tool" "alpha" "$("$work/bin/blood-linux" bhead -n 1 "$work/dir/a.txt")"

# --- multi-file, signed counts, -i/-n and -- ---------------------------------
printf 'a\nb\nc\nd\ne\n' > "$work/five.txt"
printf 'one\ntwo\n' > "$work/two.txt"
check "bhead -n -2 drops the last two lines" $'a\nb\nc' "$("$BIN" bhead -n -2 "$work/five.txt")"
check "bhead -c -2 drops the last two bytes" $'a\nb\nc\nd' "$("$BIN" bhead -c -2 "$work/five.txt")"
check "bhead -n -0 keeps everything" "5" "$("$BIN" bhead -n -0 "$work/five.txt" | wc -l | tr -d ' ')"
check "btail -n +3 starts at line three" $'c\nd\ne' "$("$BIN" btail -n +3 "$work/five.txt")"
check "btail -n +0 keeps everything" "5" "$("$BIN" btail -n +0 "$work/five.txt" | wc -l | tr -d ' ')"
check "btail -c +3 starts at byte three" $'b\nc\nd\ne' "$("$BIN" btail -c +3 "$work/five.txt")"
check "bhead -n -2 from standard input" $'1\n2' "$(printf '1\n2\n3\n4\n' | "$BIN" bhead -n -2)"
check "bhead prints a header per file" $'==> '"$work"$'/two.txt <==\none' "$("$BIN" bhead -n 1 "$work/five.txt" "$work/two.txt" | tail -2)"
check "bhead headers separate the files with a blank line" "1" "$("$BIN" bhead -n 1 "$work/five.txt" "$work/two.txt" | grep -c '^$')"
check "btail prints a header per file" $'==> '"$work"$'/two.txt <==\ntwo' "$("$BIN" btail -n 1 "$work/five.txt" "$work/two.txt" | tail -2)"
check "a single file gets no header" "a" "$("$BIN" bhead -n 1 "$work/five.txt")"
set +e
"$BIN" bhead -n 1 "$work/two.txt" "$work/nowhere.txt" >/dev/null 2>"$work/err.txt"; status=$?
set -e
check_status "a missing file among several exits 1" 1 "$status"
check "a missing file among several is named" "bhead: cannot read '$work/nowhere.txt'" "$(cat "$work/err.txt")"
set +e
"$BIN" bhead -n - >/dev/null 2>&1; status=$?
set -e
check_status "bhead refuses a lone sign" 2 "$status"

printf 'new\n' > "$work/mv-new.txt"
printf 'old\n' > "$work/mv-old.txt"
set +e
"$BIN" bmv -n "$work/mv-new.txt" "$work/mv-old.txt" 2>"$work/err.txt"; status=$?
set -e
check_status "bmv -n on an existing destination exits 1" 1 "$status"
check "bmv -n message" "bmv: not replacing '$work/mv-old.txt'" "$(cat "$work/err.txt")"
check "bmv -n keeps the destination" "old" "$(cat "$work/mv-old.txt")"
check "bmv -n keeps the source" "new" "$(cat "$work/mv-new.txt")"
printf 'n\n' | "$BIN" bmv -i "$work/mv-new.txt" "$work/mv-old.txt" 2>"$work/err.txt" || true
check "bmv -i asks on standard error" "bmv: overwrite '$work/mv-old.txt'? " "$(cat "$work/err.txt")"
check "bmv -i keeps the destination on no" "old" "$(cat "$work/mv-old.txt")"
printf 'y\n' | "$BIN" bmv -i "$work/mv-new.txt" "$work/mv-old.txt" 2>/dev/null
check "bmv -i replaces on yes" "new" "$(cat "$work/mv-old.txt")"
printf 'copy\n' > "$work/cp-new.txt"
printf 'keep\n' > "$work/cp-old.txt"
set +e
"$BIN" bcp -n "$work/cp-new.txt" "$work/cp-old.txt" 2>"$work/err.txt"; status=$?
set -e
check_status "bcp -n on an existing destination exits 1" 1 "$status"
check "bcp -n message" "bcp: not replacing '$work/cp-old.txt'" "$(cat "$work/err.txt")"
check "bcp -n keeps the destination" "keep" "$(cat "$work/cp-old.txt")"
printf 'y\n' | "$BIN" bcp -i "$work/cp-new.txt" "$work/cp-old.txt" 2>/dev/null
check "bcp -i replaces on yes" "copy" "$(cat "$work/cp-old.txt")"
printf 'dash\n' > "$work/-dashed.txt"
check "bcp -- takes a name that starts with a dash" "dash" "$("$BIN" bcp -- "$work/-dashed.txt" "$work/dashed-copy.txt"; cat "$work/dashed-copy.txt" | tr -d '\n')"
check "bstat -- reads a dashed name" "5" "$("$BIN" bstat -- "$work/-dashed.txt" | awk '/^size:/ {print $2}')"
check "bcat -- reads a dashed name" "dash" "$("$BIN" bcat -- "$work/-dashed.txt")"
check "bdirname -- treats a dashed operand as a path" "." "$("$BIN" bdirname -- -dashed)"
check "btouch -- creates a dashed name" "yes" "$("$BIN" btouch -- "$work/-touched.txt"; [ -f "$work/-touched.txt" ] && echo yes || echo no)"
set +e
"$work/bin/bls" "$work/nowhere" 2>"$work/err.txt"; status=$?
set -e
check_status "a bls link reports a missing path as bls" 1 "$status"
contains "a bls link names bls in its error" "bls: cannot access" "$(cat "$work/err.txt")"


# --- -q/-v/-z, verbose output and per-file -i/-n ------------------------------
check "bhead -q prints no headers for two files" $'a\none' "$("$BIN" bhead -q -n 1 "$work/five.txt" "$work/two.txt")"
check "bhead -v prints a header for one file" $'==> '"$work"$'/five.txt <==\na' "$("$BIN" bhead -v -n 1 "$work/five.txt")"
check "btail -q prints no headers for two files" $'e\ntwo' "$("$BIN" btail -q -n 1 "$work/five.txt" "$work/two.txt")"
check "btail -v prints a header for one file" $'==> '"$work"$'/five.txt <==\ne' "$("$BIN" btail -v -n 1 "$work/five.txt")"
printf 'a\0b\0c\0' > "$work/nul.dat"
check "bhead -z -n 2 counts NUL records" "a b " "$("$BIN" bhead -z -n 2 "$work/nul.dat" | tr '\0' ' ')"
check "btail -z -n 1 counts NUL records" "c " "$("$BIN" btail -z -n 1 "$work/nul.dat" | tr '\0' ' ')"
check "bhead -z -n -1 drops the last record" "a b " "$("$BIN" bhead -z -n -1 "$work/nul.dat" | tr '\0' ' ')"
check "btail -z -n +2 starts at the second record" "b c " "$("$BIN" btail -z -n +2 "$work/nul.dat" | tr '\0' ' ')"
check "bhead -z from standard input" "x " "$(printf 'x\0y\0' | "$BIN" bhead -z -n 1 | tr '\0' ' ')"
contains "bhead --help mentions -q and -z" "-q  never print a header" "$("$BIN" bhead --help)"
contains "btail --help mentions -z" "-z  NUL-terminated records" "$("$BIN" btail --help)"
printf 'one\n' > "$work/v1.txt"
printf 'two\n' > "$work/v2.txt"
want_brm=$(printf "removed '%s'
removed '%s'" "$work/v1.txt" "$work/v2.txt")
check "brm -v names every removed path" "$want_brm" "$("$BIN" brm -v "$work/v1.txt" "$work/v2.txt")"
printf 'c\n' > "$work/v3.txt"
check "bcp -v names the copy" "copied '$work/v3.txt' -> '$work/v4.txt'" "$("$BIN" bcp -v "$work/v3.txt" "$work/v4.txt")"
check "bmv -v names the rename" "renamed '$work/v4.txt' -> '$work/v5.txt'" "$("$BIN" bmv -v "$work/v4.txt" "$work/v5.txt")"
mkdir -p "$work/treeA/sub" "$work/treeB/treeA"
printf 'new\n' > "$work/treeA/keep.txt"
printf 'fresh\n' > "$work/treeA/extra.txt"
printf 'old\n' > "$work/treeB/treeA/keep.txt"
"$BIN" bcp -rn "$work/treeA" "$work/treeB"
check "bcp -rn keeps an existing file in the tree" "old" "$(cat "$work/treeB/treeA/keep.txt")"
check "bcp -rn still copies the new file" "fresh" "$(cat "$work/treeB/treeA/extra.txt")"
printf 'n\nn\n' | "$BIN" bcp -ri "$work/treeA" "$work/treeB" 2>"$work/err.txt"
contains "bcp -ri asks for each file in the tree" "bcp: overwrite '$work/treeB/treeA/keep.txt'?" "$(cat "$work/err.txt")"
contains "bcp -ri asks again for the second file" "bcp: overwrite '$work/treeB/treeA/extra.txt'?" "$(cat "$work/err.txt")"
check "bcp -ri keeps the file on no" "old" "$(cat "$work/treeB/treeA/keep.txt")"
printf 'y\ny\n' | "$BIN" bcp -ri "$work/treeA" "$work/treeB" 2>/dev/null
check "bcp -ri replaces on yes" "new" "$(cat "$work/treeB/treeA/keep.txt")"

# --- text tools: bseq bnl btee btr buniq bcut brealpath -----------------------
printf 'a\nb\nb\nc\n' > "$work/reps.txt"
printf 'k1:v1:v2\nk2:v3:v4\n' > "$work/fields.txt"
check "bseq counts to a number" "$(printf '1\n2\n3')" "$("$BIN" bseq 3)"
check "bseq -s joins with a separator" "1,2,3" "$("$BIN" bseq -s , 3)"
check "bseq takes first step last" "$(printf '2\n4\n6')" "$("$BIN" bseq 2 2 6)"
check "bseq zero step exits 1" "1" "$("$BIN" bseq 1 0 3 >/dev/null 2>&1; echo $?)"
"$BIN" bseq 1 0 3 >/dev/null 2>"$work/err.txt" || true
contains "bseq zero step message" "bseq: step must not be zero" "$(cat "$work/err.txt")"
"$BIN" bseq >/dev/null 2>"$work/err.txt" || true
contains "bseq missing operand prints its usage" "usage: blood-linux bseq" "$(cat "$work/err.txt")"
check "bnl numbers lines" "$(printf '     1\ta\n     2\tb\n     3\tb\n     4\tc')" "$("$BIN" bnl "$work/reps.txt")"
check "bnl reads standard input" "     1	only" "$(printf 'only\n' | "$BIN" bnl)"
check "btr translates a range" "tuvxyz" "$(printf 'abcxyz\n' | "$BIN" btr a-c t-v)"
check "btr -d deletes characters" "hello" "$(printf 'h-e-l-l-o\n' | "$BIN" btr -d -- -$(printf '\n'))"
check "buniq drops adjacent repeats" "$(printf 'a\nb\nc')" "$("$BIN" buniq "$work/reps.txt")"
check "buniq -c counts them" "$(printf '      1 a\n      2 b\n      1 c')" "$("$BIN" buniq -c "$work/reps.txt")"
check "bcut -f picks fields" "$(printf 'k1:v2\nk2:v4')" "$("$BIN" bcut -f 1,3 -d : "$work/fields.txt")"
check "bcut -c picks characters" "$(printf 'k1\nk2')" "$("$BIN" bcut -c 1-2 "$work/fields.txt")"
"$BIN" bcut "$work/fields.txt" >/dev/null 2>"$work/err.txt" || true
contains "bcut without a list prints its usage" "usage: blood-linux bcut" "$(cat "$work/err.txt")"
check "bcut rejects an empty selection" "2" "$("$BIN" bcut -c '' "$work/fields.txt" >/dev/null 2>&1; echo $?)"
check "btee copies stdin to stdout" "piped" "$(printf 'piped\n' | "$BIN" btee "$work/tee.txt")"
check "btee writes the file too" "piped" "$(cat "$work/tee.txt")"
printf 'more\n' | "$BIN" btee -a "$work/tee.txt" >/dev/null
check "btee -a appends" "piped more" "$(tr '\n' ' ' < "$work/tee.txt" | sed 's/ $//')"
check "btee writes every file operand" "duo" "$(printf 'duo\n' | "$BIN" btee "$work/t1.txt" "$work/t2.txt")"
check "brealpath resolves a path" "$(cd "$work" && pwd -P)/fields.txt" "$("$BIN" brealpath "$work/fields.txt")"
check "brealpath resolves dot segments" "$(cd "$work" && pwd -P)/reps.txt" "$("$BIN" brealpath "$work/./sub/../reps.txt")"
check "brealpath resolves a missing path like realpath" "$(cd "$work" && pwd -P)/absent" "$("$BIN" brealpath "$work/absent")"
for t in bseq bnl btee btr buniq bcut brealpath; do
  contains "$t --help prints a usage line" "usage: blood-linux $t" "$("$BIN" "$t" --help)"
done
contains "the help index lists bseq" "bseq" "$("$BIN" --help)"

# --- bsort and bfind -----------------------------------------------------------
printf 'pear\napple\nbanana\napple\n' > "$work/fruit.txt"
printf '10\n9\n100\n' > "$work/nums.txt"
check "bsort sorts lines" "$(printf 'apple\napple\nbanana\npear')" "$("$BIN" bsort "$work/fruit.txt")"
check "bsort -r reverses" "$(printf 'pear\nbanana\napple\napple')" "$("$BIN" bsort -r "$work/fruit.txt")"
check "bsort -u drops repeats" "$(printf 'apple\nbanana\npear')" "$("$BIN" bsort -u "$work/fruit.txt")"
check "bsort -n compares numbers" "$(printf '9\n10\n100')" "$("$BIN" bsort -n "$work/nums.txt")"
check "bsort reads standard input" "$(printf 'a\nb')" "$(printf 'b\na\n' | "$BIN" bsort)"
check "bsort -nu combines" "$(printf '9\n10\n100')" "$("$BIN" bsort -nu "$work/nums.txt")"
"$BIN" bsort -Z "$work/fruit.txt" >/dev/null 2>"$work/err.txt" || true
contains "bsort rejects an unknown option" "bsort: invalid option" "$(cat "$work/err.txt")"
check "bsort unknown option exits 2" "2" "$("$BIN" bsort -Z "$work/fruit.txt" >/dev/null 2>&1; echo $?)"
mkdir -p "$work/froot/sub"
printf 'leaf\n' > "$work/froot/leaf.txt"
printf 'deep\n' > "$work/froot/sub/deep.txt"
ln -s sub "$work/froot/link"
check "bfind walks the tree sorted" "$(printf '%s\n' "$work/froot" "$work/froot/leaf.txt" "$work/froot/link" "$work/froot/sub" "$work/froot/sub/deep.txt")" "$("$BIN" bfind "$work/froot")"
check "bfind -name filters by glob" "$(printf '%s\n' "$work/froot/leaf.txt" "$work/froot/sub/deep.txt")" "$("$BIN" bfind "$work/froot" -name '*.txt')"
check "bfind -type f" "$(printf '%s\n' "$work/froot/leaf.txt" "$work/froot/sub/deep.txt")" "$("$BIN" bfind "$work/froot" -type f)"
check "bfind -type d stops at the given depth" "$(printf '%s\n' "$work/froot" "$work/froot/sub")" "$("$BIN" bfind "$work/froot" -type d -maxdepth 1)"
check "bfind -type l shows the link only" "$work/froot/link" "$("$BIN" bfind "$work/froot" -type l)"
check "bfind does not descend through a link" "0" "$("$BIN" bfind "$work/froot/link" -name 'deep.txt' | wc -l | tr -d ' ')"
check "bfind default operand is the current directory" "$(printf '%s\n' . ./leaf.txt ./link ./sub ./sub/deep.txt)" "$(cd "$work/froot" && "$BIN" bfind)"
"$BIN" bfind "$work/absent" >/dev/null 2>"$work/err.txt" || true
contains "bfind missing path message" "bfind: cannot access" "$(cat "$work/err.txt")"
check "bfind missing path exits 1" "1" "$("$BIN" bfind "$work/absent" >/dev/null 2>&1; echo $?)"
check "bfind unknown type exits 2" "2" "$("$BIN" bfind "$work/froot" -type q >/dev/null 2>&1; echo $?)"
for t in bsort bfind; do
  contains "$t --help prints a usage line" "usage: blood-linux $t" "$("$BIN" "$t" --help)"
done
contains "the help index lists bsort" "bsort" "$("$BIN" --help)"
contains "the help index lists bfind" "bfind" "$("$BIN" --help)"

# --- mtime preservation and the documented blocked flags -----------------------
printf 'm\n' > "$work/mt-src.txt"
touch -d '2020-01-02 03:04:05' "$work/mt-src.txt"
"$BIN" bcp "$work/mt-src.txt" "$work/mt-copy.txt"
check "bcp preserves the modification time" "$(stat -c %Y "$work/mt-src.txt")" "$(stat -c %Y "$work/mt-copy.txt")"
mkdir -p "$work/mt-tree"
printf 't\n' > "$work/mt-tree/inner.txt"
touch -d '2020-01-02 03:04:05' "$work/mt-tree/inner.txt"
"$BIN" bcp -r "$work/mt-tree" "$work/mt-tree-copy"
check "bcp -r preserves a file's time" "$(stat -c %Y "$work/mt-tree/inner.txt")" "$(stat -c %Y "$work/mt-tree-copy/inner.txt")"
check "bls -s reports the blocked flag" "2" "$("$BIN" bls -s "$work" >/dev/null 2>&1; echo $?)"
"$BIN" bls -s "$work" >/dev/null 2>"$work/err.txt" || true
contains "bls -s explains itself" "needs a block count" "$(cat "$work/err.txt")"
check "btail -f reports the blocked flag" "2" "$("$BIN" btail -f "$work/mt-src.txt" >/dev/null 2>&1; echo $?)"
"$BIN" btail --follow "$work/mt-src.txt" >/dev/null 2>"$work/err.txt" || true
contains "btail -f explains itself" "needs a polling clock" "$(cat "$work/err.txt")"
check "bls still accepts a path that starts with a dash after --" "0" "$("$BIN" bls -- "$work/mt-src.txt" >/dev/null 2>&1; echo $?)"

mkdir -p "$work/rv-tree/sub"
printf 'a\n' > "$work/rv-tree/a.txt"
printf 'b\n' > "$work/rv-tree/sub/b.txt"
check "brm -rv lists every file it removes" "$(printf "removed '%s'\nremoved '%s'\nremoved '%s'\nremoved '%s'" "$work/rv-tree/a.txt" "$work/rv-tree/sub/b.txt" "$work/rv-tree/sub" "$work/rv-tree")" "$("$BIN" brm -rv "$work/rv-tree")"
check "brm -rv removed the tree" "1" "$([ -e "$work/rv-tree" ] && echo 0 || echo 1)"

printf 'integration: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
