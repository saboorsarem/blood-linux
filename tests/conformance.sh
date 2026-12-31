#!/usr/bin/env bash
# Differential conformance: run blood-linux tools and their GNU coreutils counterparts on the same
# fixtures and require the same stdout (or the same exit status where output is a message).
# Output shapes that intentionally differ are listed in docs/DESIGN.md ("Conformance" section) and
# are compared after the stated normalisation here:
#   * bwc pads its counts differently from wc, so only the three numbers are compared;
#   * bls -l prints ISO-8601 mtimes, so only the non-long forms are compared byte for byte.
# Usage: tests/conformance.sh [path-to-blood-linux]
set -uo pipefail
export LC_ALL=C

BIN=${1:-./blood-linux}
case "$BIN" in /*) ;; *) BIN="$PWD/$BIN" ;; esac
if [ ! -x "$BIN" ]; then printf 'conformance: %s is not executable\n' "$BIN" >&2; exit 2; fi
for ref in ls cat wc head tail echo mkdir rmdir rm cp mv touch basename dirname seq nl tr uniq cut tee realpath sort find; do
    if ! command -v "$ref" >/dev/null 2>&1; then
        printf 'conformance: coreutils %s is missing\n' "$ref" >&2
        exit 2
    fi
done

pass=0
fail=0

same() { # label ours reference
    if [ "$2" = "$3" ]; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1))
        printf 'MISMATCH %s\n  coreutils:  %s\n  blood-linux: %s\n' "$1" "$(printf '%s' "$3" | head -c 300)" "$(printf '%s' "$2" | head -c 300)"
    fi
}

status_is() { # label want got
    if [ "$2" = "$3" ]; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1))
        printf 'MISMATCH %s: coreutils status %s, blood-linux status %s\n' "$1" "$2" "$3"
    fi
}

ours() { "$BIN" "$@" 2>/dev/null; }
ref() { "$@" 2>/dev/null; }
status_of() { "$@" >/dev/null 2>&1; printf '%s' "$?"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

# --- fixtures ----------------------------------------------------------------
printf 'alpha\nbeta\ngamma\n' > lines.txt
printf 'no trailing newline' > noeol.txt
: > empty.txt
printf '\000\001\002\377binary\n' > bin.dat
printf 'one two three\nfour five\n\nseven\n' > words.txt
mkdir -p tree/inner
printf 'leaf\n' > tree/leaf.txt
printf 'deep\n' > tree/inner/deep.txt
mkdir -p listing/emptydir
printf '#!/bin/sh\n' > listing/run.sh
chmod 755 listing/run.sh
ln -s run.sh listing/link

# --- bcat vs cat -------------------------------------------------------------
same "bcat file" "$(ours bcat lines.txt)" "$(ref cat lines.txt)"
same "bcat empty file" "$(ours bcat empty.txt)" "$(ref cat empty.txt)"
same "bcat no trailing newline" "$(ours bcat noeol.txt)" "$(ref cat noeol.txt)"
same "bcat binary bytes" "$(ours bcat bin.dat | od -An -tx1)" "$(ref cat bin.dat | od -An -tx1)"
same "bcat two files" "$(ours bcat lines.txt words.txt)" "$(ref cat lines.txt words.txt)"
same "bcat standard input" "$(ours bcat < lines.txt)" "$(ref cat < lines.txt)"

# --- bwc vs wc ---------------------------------------------------------------
same "bwc numbers" "$(ours bwc words.txt | awk '{print $1, $2, $3}')" "$(ref wc words.txt | awk '{print $1, $2, $3}')"
same "bwc -l" "$(ours bwc -l words.txt | awk '{print $1}')" "$(ref wc -l words.txt | awk '{print $1}')"
same "bwc -w" "$(ours bwc -w words.txt | awk '{print $1}')" "$(ref wc -w words.txt | awk '{print $1}')"
same "bwc -c" "$(ours bwc -c words.txt | awk '{print $1}')" "$(ref wc -c words.txt | awk '{print $1}')"
same "bwc two files and total" "$(ours bwc words.txt lines.txt | awk '{print $1, $2, $3}')" "$(ref wc words.txt lines.txt | awk '{print $1, $2, $3}')"
same "bwc standard input" "$(ours bwc < words.txt | awk '{print $1, $2, $3}')" "$(ref wc < words.txt | awk '{print $1, $2, $3}')"
same "bwc empty file" "$(ours bwc empty.txt | awk '{print $1, $2, $3}')" "$(ref wc empty.txt | awk '{print $1, $2, $3}')"

# --- bhead / btail vs head / tail -------------------------------------------
for n in 0 1 2 99; do
    same "bhead -n $n" "$(ours bhead -n "$n" lines.txt)" "$(ref head -n "$n" lines.txt)"
    same "btail -n $n" "$(ours btail -n "$n" lines.txt)" "$(ref tail -n "$n" lines.txt)"
done
same "bhead default" "$(ours bhead lines.txt)" "$(ref head lines.txt)"
same "btail default" "$(ours btail lines.txt)" "$(ref tail lines.txt)"
same "bhead no trailing newline" "$(ours bhead -n 1 noeol.txt)" "$(ref head -n 1 noeol.txt)"
same "bhead empty file" "$(ours bhead empty.txt)" "$(ref head empty.txt)"
same "btail empty file" "$(ours btail empty.txt)" "$(ref tail empty.txt)"
same "bhead standard input" "$(ours bhead -n 2 < lines.txt)" "$(ref head -n 2 < lines.txt)"
same "btail standard input" "$(ours btail -n 2 < lines.txt)" "$(ref tail -n 2 < lines.txt)"

# --- bhead / btail byte mode and a large input ---------------------------------
seq 1 200000 > big.txt
same "bhead -n 3 of a 200000-line file" "$(ours bhead -n 3 big.txt)" "$(ref head -n 3 big.txt)"
same "btail -n 3 of a 200000-line file" "$(ours btail -n 3 big.txt)" "$(ref tail -n 3 big.txt)"
same "bhead -n 199999 of a large file" "$(ours bhead -n 199999 big.txt | cksum)" "$(ref head -n 199999 big.txt | cksum)"
same "btail -n 50000 of a large file" "$(ours btail -n 50000 big.txt | cksum)" "$(ref tail -n 50000 big.txt | cksum)"
same "bhead -c 10" "$(ours bhead -c 10 words.txt)" "$(ref head -c 10 words.txt)"
same "btail -c 10" "$(ours btail -c 10 words.txt)" "$(ref tail -c 10 words.txt)"
same "bhead -c 0" "$(ours bhead -c 0 words.txt | wc -c)" "$(ref head -c 0 words.txt | wc -c)"
same "btail -c 0" "$(ours btail -c 0 words.txt | wc -c)" "$(ref tail -c 0 words.txt | wc -c)"
same "bhead -c past the end" "$(ours bhead -c 999 lines.txt)" "$(ref head -c 999 lines.txt)"
same "bhead -c from standard input" "$(ours bhead -c 5 < words.txt)" "$(ref head -c 5 < words.txt)"
same "btail -c from standard input" "$(ours btail -c 5 < words.txt)" "$(ref tail -c 5 < words.txt)"

# --- signed counts, several files, and mv -n/-i --------------------------------
same "bhead -n -2" "$(ours bhead -n -2 lines.txt)" "$(ref head -n -2 lines.txt)"
same "bhead -c -2" "$(ours bhead -c -2 lines.txt)" "$(ref head -c -2 lines.txt)"
same "bhead -n -0" "$(ours bhead -n -0 lines.txt)" "$(ref head -n -0 lines.txt)"
same "btail -n +2" "$(ours btail -n +2 lines.txt)" "$(ref tail -n +2 lines.txt)"
same "btail -n +0" "$(ours btail -n +0 lines.txt)" "$(ref tail -n +0 lines.txt)"
same "btail -c +3" "$(ours btail -c +3 lines.txt)" "$(ref tail -c +3 lines.txt)"
same "bhead -n -2 of standard input" "$(ours bhead -n -2 < lines.txt)" "$(ref head -n -2 < lines.txt)"
same "bhead two files" "$(ours bhead -n 1 lines.txt words.txt)" "$(ref head -n 1 lines.txt words.txt)"
same "btail two files" "$(ours btail -n 1 lines.txt words.txt)" "$(ref tail -n 1 lines.txt words.txt)"
same "bhead two files with -c" "$(ours bhead -c 3 lines.txt words.txt)" "$(ref head -c 3 lines.txt words.txt)"
same "bhead a missing file among several" "$(ours bhead -n 1 lines.txt missing.txt 2>/dev/null)" "$(ref head -n 1 lines.txt missing.txt 2>/dev/null)"
printf 'new
' > mv-n-src.txt
printf 'old
' > mv-n-dst.txt
# coreutils versions differ on the status of `mv -n`, so only the outcome is compared here.
"$BIN" bmv -n mv-n-src.txt mv-n-dst.txt >/dev/null 2>&1
same "bmv -n leaves the destination" "$(cat mv-n-dst.txt)" "old"
same "bmv -n leaves the source" "$(cat mv-n-src.txt)" "new"
printf 'n
' | "$BIN" bmv -i mv-n-src.txt mv-n-dst.txt >/dev/null 2>&1
printf 'n
' | mv -i mv-n-src.txt mv-n-dst.txt >/dev/null 2>&1
same "bmv -i keeps the destination on no" "$(cat mv-n-dst.txt)" "old"

# --- header control, NUL records, odd names, symlinks, permissions ------------
same "bhead -q two files" "$(ours bhead -q -n 1 lines.txt words.txt)" "$(ref head -q -n 1 lines.txt words.txt)"
same "bhead -v one file" "$(ours bhead -v -n 1 lines.txt)" "$(ref head -v -n 1 lines.txt)"
same "btail -q two files" "$(ours btail -q -n 1 lines.txt words.txt)" "$(ref tail -q -n 1 lines.txt words.txt)"
same "btail -v one file" "$(ours btail -v -n 1 lines.txt)" "$(ref tail -v -n 1 lines.txt)"
printf 'a\0b\0c\0' > nul.dat
same "bhead -z -n 2" "$(ours bhead -z -n 2 nul.dat | od -An -c)" "$(ref head -z -n 2 nul.dat | od -An -c)"
same "btail -z -n 1" "$(ours btail -z -n 1 nul.dat | od -An -c)" "$(ref tail -z -n 1 nul.dat | od -An -c)"
same "bhead -z -n -1" "$(ours bhead -z -n -1 nul.dat | od -An -c)" "$(ref head -z -n -1 nul.dat | od -An -c)"
same "btail -z -n +2" "$(ours btail -z -n +2 nul.dat | od -An -c)" "$(ref tail -z -n +2 nul.dat | od -An -c)"
same "bhead -z -c 3" "$(ours bhead -z -c 3 nul.dat | od -An -c)" "$(ref head -z -c 3 nul.dat | od -An -c)"
printf 'with space\n' > "a file with spaces.txt"
printf 'dash\n' > ./-leading-dash.txt
printf 'dots\n' > ".hidden font.txt"
mkdir -p odd-names
printf 'x\n' > "odd-names/name with space.txt"
printf 'x\n' > "odd-names/name'quote.txt"
printf 'x\n' > "odd-names/-leading.txt"
same "bcat of a name with spaces" "$(ours bcat "a file with spaces.txt")" "$(ref cat "a file with spaces.txt")"
same "bcat of a hidden name" "$(ours bcat ".hidden font.txt")" "$(ref cat ".hidden font.txt")"
same "bcat -- of a leading dash" "$(ours bcat -- ./-leading-dash.txt)" "$(ref cat -- ./-leading-dash.txt)"
same "bls of odd names" "$(ours bls odd-names | sort)" "$(ref ls odd-names | sort)"
same "bls -a of odd names" "$(ours bls -a odd-names | sort)" "$(ref ls -a odd-names | sort)"
same "bls -F of odd names" "$(ours bls -F odd-names | sort)" "$(ref ls -F odd-names | sort)"
same "bwc of a name with spaces" "$(ours bwc "a file with spaces.txt" | awk '{print $1, $2, $3}')" "$(ref wc "a file with spaces.txt" | awk '{print $1, $2, $3}')"
mkdir -p empty-dir
same "bls of an empty directory" "$(ours bls empty-dir | wc -l)" "$(ref ls empty-dir | wc -l)"
same "bls -a of an empty directory" "$(ours bls -a empty-dir | sort | tr '\n' ' ')" "$(ref ls -a empty-dir | sort | tr '\n' ' ')"
mkdir -p links-dir
printf 'target\n' > links-dir/real.txt
ln -sf real.txt links-dir/soft.txt
ln -sf nowhere links-dir/dangling.txt
same "bls -F of a directory with symlinks" "$(ours bls -F links-dir | sort)" "$(ref ls -F links-dir | sort)"
same "bls of a directory with symlinks" "$(ours bls links-dir | sort)" "$(ref ls links-dir | sort)"
same "bcat of a dangling link exits alike" "$(status_of "$BIN" bcat links-dir/dangling.txt)" "$(status_of cat links-dir/dangling.txt)"
status_is "bls of a missing directory exits 1" 1 "$(status_of "$BIN" bls no-such-dir)"
same "bstat of a missing path" "$(status_of "$BIN" bstat no-such-file)" "$(status_of stat no-such-file 2>/dev/null)"
printf 'secret\n' > locked.txt
chmod 000 locked.txt
if [ "$(id -u)" -ne 0 ]; then
    same "bcat of an unreadable file exits alike" "$(status_of "$BIN" bcat locked.txt)" "$(status_of cat locked.txt)"
    same "bcat of an unreadable file prints nothing" "$(ours bcat locked.txt | wc -c)" "$(ref cat locked.txt | wc -c)"
    status_is "bls of an unreadable directory exits 1" 1 "$(status_of "$BIN" bls locked-dir)"
fi
chmod 755 locked-dir
chmod 644 locked.txt

# --- bls vs ls (short forms compare byte for byte) ---------------------------
same "bls plain" "$(ours bls listing | sort)" "$(ref ls listing | sort)"
same "bls current directory" "$(ours bls | sort)" "$(ref ls | sort)"
same "bls -a" "$(ours bls -a listing | sort)" "$(ref ls -a listing | sort)"
same "bls -F" "$(ours bls -F listing | sort)" "$(ref ls -F listing | sort)"
same "bls -d" "$(ours bls -d listing)" "$(ref ls -d listing)"
same "bls -Fd" "$(ours bls -Fd listing)" "$(ref ls -Fd listing)"
same "bls -ld? no: bls -d on a file" "$(ours bls -d lines.txt)" "$(ref ls -d lines.txt)"
same "bls -a -F" "$(ours bls -aF listing | sort)" "$(ref ls -aF listing | sort)"

# --- becho vs echo -----------------------------------------------------------
same "becho words" "$(ours becho hello world)" "$(ref echo hello world)"
same "becho empty" "$(ours becho)" "$(ref echo)"
same "becho -n" "$(ours becho -n hi | od -An -c)" "$(ref echo -n hi | od -An -c)"

# --- bdirname / bbasename vs dirname / basename ------------------------------
for p in "a/b" "a/b/c" "/a" "/a/b" "a" "a/" "a/b/" "/" "//" "//a" "." ".."; do
    same "bdirname [$p]" "$(ours bdirname "$p")" "$(ref dirname "$p")"
done
for p in "a/b" "/a" "a" "a/" "/a/b/" "/" "//" "" "a//" "." ".." "a/b.txt"; do
    same "bbasename [$p]" "$(ours bbasename "$p")" "$(ref basename "$p")"
done
same "bdirname two paths" "$(ours bdirname a/b c/d | tr '\n' ' ')" "$(ref dirname a/b c/d | tr '\n' ' ')"
# GNU basename treats its second operand as a suffix, so the multiple-path form is
# only checked against the loop above; blood-linux prints one line per path.

# --- bmkdir vs mkdir ---------------------------------------------------------
status_is "bmkdir existing directory" "$(status_of mkdir listing)" "$(status_of "$BIN" bmkdir listing)"
status_is "bmkdir -p nested" "$(status_of mkdir -p mk/ref/deep)" "$(status_of "$BIN" bmkdir -p mk/ours/deep)"
same "bmkdir -p creates the tree" "$(cd mk/ours && find . -type d | sort)" "$(cd mk/ref && find . -type d | sort)"
status_is "bmkdir plain" "$(status_of mkdir ladder-ref)" "$(status_of "$BIN" bmkdir ladder-ours)"
same "bmkdir plain creates one directory" "$( [ -d ladder-ours ] && echo dir)" "$( [ -d ladder-ref ] && echo dir)"
status_is "bmkdir missing parent" "$(status_of mkdir no/parent/here)" "$(status_of "$BIN" bmkdir no/parent/here)"

# --- brmdir vs rmdir ---------------------------------------------------------
status_is "brmdir non-empty directory" "$(status_of rmdir tree/inner)" "$(status_of "$BIN" brmdir tree/inner)"
mkdir -p rmdir-ref rmdir-ours
status_is "brmdir empty directory" "$(status_of rmdir rmdir-ref)" "$(status_of "$BIN" brmdir rmdir-ours)"
status_is "brmdir missing path" "$(status_of rmdir no-such-dir)" "$(status_of "$BIN" brmdir no-such-dir)"

# --- btouch vs touch ---------------------------------------------------------
ref touch new-ref.txt
ours btouch new-ours.txt
same "btouch creates a file" "$( [ -f new-ours.txt ] && echo yes || echo no)" "$( [ -f new-ref.txt ] && echo yes || echo no)"
ref touch -d '2001-02-03 04:05:06' old-ref.txt
ref touch -d '2001-02-03 04:05:06' old-ours.txt
ref touch old-ref.txt
ours btouch old-ours.txt
same "btouch bumps an existing file's mtime" "$( [ "$(date -r old-ours.txt +%Y)" -gt 2020 ] && echo bumped)" "$( [ "$(date -r old-ref.txt +%Y)" -gt 2020 ] && echo bumped)"
same "btouch keeps the content" "$(printf 'keep\n' > keep-ours.txt; ours btouch keep-ours.txt; cat keep-ours.txt)" "keep"

# --- brm vs rm ---------------------------------------------------------------
printf 'x\n' > del-ref.txt
printf 'x\n' > del-ours.txt
status_is "brm removes a file" "$(status_of rm del-ref.txt)" "$(status_of "$BIN" brm del-ours.txt)"
same "brm both files are gone" "$([ -e del-ref.txt ] && echo here || echo gone)" "$([ -e del-ours.txt ] && echo here || echo gone)"
status_is "brm missing file" "$(status_of rm del-ref.txt)" "$(status_of "$BIN" brm del-ours.txt)"
status_is "brm -f missing file" "$(status_of rm -f del-ref.txt)" "$(status_of "$BIN" brm -f del-ours.txt)"
cp -r tree tree-ref; cp -r tree tree-ours
status_is "brm -r removes a tree" "$(status_of rm -r tree-ref)" "$(status_of "$BIN" brm -r tree-ours)"
same "brm -r both trees are gone" "$([ -e tree-ref ] && echo here || echo gone)" "$([ -e tree-ours ] && echo here || echo gone)"

# --- bcp vs cp ---------------------------------------------------------------
ref cp lines.txt copy-ref.txt
ours bcp lines.txt copy-ours.txt
same "bcp copies the bytes" "$(cat copy-ours.txt)" "$(cat copy-ref.txt)"
status_is "bcp refuses a directory without -r" "$(status_of cp tree cp-ref-tree)" "$(status_of "$BIN" bcp tree cp-ours-tree)"
ref cp -r tree cp-ref-tree
ours bcp -r tree cp-ours-tree
same "bcp -r copies the tree" "$(cd cp-ours-tree && find . | sort | while read -r f; do [ -f "$f" ] && printf '%s:%s\n' "$f" "$(cat "$f")" || printf '%s/\n' "$f"; done)" "$(cd cp-ref-tree && find . | sort | while read -r f; do [ -f "$f" ] && printf '%s:%s\n' "$f" "$(cat "$f")" || printf '%s/\n' "$f"; done)"
mkdir into-ref into-ours
ref cp lines.txt into-ref
ours bcp lines.txt into-ours
same "bcp into a directory uses the source name" "$(ls into-ours)" "$(ls into-ref)"
status_is "bcp refuses to copy a directory into itself" "$(status_of cp -r tree tree/inner)" "$(status_of "$BIN" bcp -r tree tree/inner)"
cp -r tree selfcheck-tree
status_of "$BIN" bcp -r selfcheck-tree selfcheck-tree/inner >/dev/null
same "bcp into itself creates nothing" "$([ -e selfcheck-tree/inner/selfcheck-tree ] && echo grew || echo same)" "same"
status_is "bcp missing source" "$(status_of cp no-such.txt x-ref.txt)" "$(status_of "$BIN" bcp no-such.txt x-ours.txt)"

# --- bmv vs mv ---------------------------------------------------------------
printf 'm\n' > mv-ref.txt
printf 'm\n' > mv-ours.txt
status_is "bmv renames a file" "$(status_of mv mv-ref.txt mv-ref2.txt)" "$(status_of "$BIN" bmv mv-ours.txt mv-ours2.txt)"
same "bmv content survives" "$(cat mv-ours2.txt 2>/dev/null)" "$(cat mv-ref2.txt 2>/dev/null)"
mkdir mvdir-ref mvdir-ours
ref mv mv-ref2.txt mvdir-ref
ours bmv mv-ours2.txt mvdir-ours
same "bmv into a directory keeps the content" "$(cat mvdir-ours/*)" "$(cat mvdir-ref/*)"
status_is "bmv missing source" "$(status_of mv no-such.txt y-ref.txt)" "$(status_of "$BIN" bmv no-such.txt y-ours.txt)"

# --- bseq vs seq -------------------------------------------------------------
same "bseq one number" "$(ours bseq 5)" "$(ref seq 5)"
same "bseq first last" "$(ours bseq 4 7)" "$(ref seq 4 7)"
same "bseq first step last" "$(ours bseq 10 3 22)" "$(ref seq 10 3 22)"
same "bseq descending" "$(ours bseq 3 1)" "$(ref seq 3 1)"
same "bseq -s separates" "$(ours bseq -s , 1 4)" "$(ref seq -s , 1 4)"
same "bseq empty range prints nothing" "$(ours bseq 5 1)" "$(ref seq 5 1)"
status_is "bseq zero step" "$(status_of seq 1 0 3)" "$(status_of "$BIN" bseq 1 0 3)"

# --- bnl vs nl ---------------------------------------------------------------
same "bnl default numbers non-empty lines" "$(ours bnl lines.txt)" "$(ref nl lines.txt)"
same "bnl numbers everything with -b a" "$(ours bnl -b a lines.txt)" "$(ref nl -b a lines.txt)"
same "bnl -b n numbers nothing" "$(ours bnl -b n lines.txt)" "$(ref nl -b n lines.txt)"
same "bnl -w narrows the column" "$(ours bnl -b a -w 2 lines.txt)" "$(ref nl -b a -w 2 lines.txt)"
same "bnl standard input" "$(ours bnl < words.txt)" "$(ref nl < words.txt)"

# --- btr vs tr ---------------------------------------------------------------
same "btr translates a range" "$(printf 'abcxyz\n' | "$BIN" btr a-c x-z)" "$(printf 'abcxyz\n' | ref tr a-c x-z)"
same "btr deletes bytes" "$(printf 'a b\tc\n' | "$BIN" btr -d ' \t')" "$(printf 'a b\tc\n' | ref tr -d ' \t')"
same "btr maps upper to lower" "$(printf 'Hello\n' | "$BIN" btr A-Z a-z)" "$(printf 'Hello\n' | ref tr A-Z a-z)"

# --- buniq vs uniq -----------------------------------------------------------
printf 'a\na\nb\na\nc\nc\n' > repeats.txt
same "buniq default" "$(ours buniq repeats.txt)" "$(ref uniq repeats.txt)"
same "buniq -c counts" "$(ours buniq -c repeats.txt)" "$(ref uniq -c repeats.txt)"
same "buniq -d repeats only" "$(ours buniq -d repeats.txt)" "$(ref uniq -d repeats.txt)"
same "buniq -u singles only" "$(ours buniq -u repeats.txt)" "$(ref uniq -u repeats.txt)"
same "buniq standard input" "$(ours buniq < repeats.txt)" "$(ref uniq < repeats.txt)"

# --- bcut vs cut -------------------------------------------------------------
printf 'alpha:beta:gamma:delta\n' > fields.txt
same "bcut -c single column" "$(ours bcut -c 2 fields.txt)" "$(ref cut -c 2 fields.txt)"
same "bcut -c a range" "$(ours bcut -c 1-3,5 fields.txt)" "$(ref cut -c 1-3,5 fields.txt)"
same "bcut -c open range" "$(ours bcut -c 4- fields.txt)" "$(ref cut -c 4- fields.txt)"
same "bcut -f fields" "$(ours bcut -f 2,4 -d : fields.txt)" "$(ref cut -f 2,4 -d : fields.txt)"
same "bcut -f default tab" "$(printf 'a\tb\tc\n' | "$BIN" bcut -f 2)" "$(printf 'a\tb\tc\n' | ref cut -f 2)"
same "bcut standard input" "$(ours bcut -c 1-3 < lines.txt)" "$(ref cut -c 1-3 < lines.txt)"

# --- btee vs tee -------------------------------------------------------------
same "btee stdout matches tee" "$(printf 'data\n' | "$BIN" btee tee-ours.txt)" "$(printf 'data\n' | ref tee tee-ref.txt)"
same "btee file content" "$(cat tee-ours.txt)" "$(cat tee-ref.txt)"
same "btee -a appends" "$(printf 'more\n' | "$BIN" btee -a tee-ours.txt >/dev/null; cat tee-ours.txt)" "$(printf 'more\n' | ref tee -a tee-ref.txt >/dev/null; cat tee-ref.txt)"

# --- brealpath vs realpath ---------------------------------------------------
mkdir -p rp/sub
printf 'x\n' > rp/sub/file.txt
same "brealpath of a file" "$(ours brealpath rp/sub/file.txt)" "$(ref realpath rp/sub/file.txt)"
same "brealpath removes dot segments" "$(ours brealpath ./rp/./sub/../sub/file.txt)" "$(ref realpath ./rp/./sub/../sub/file.txt)"

# --- bsort vs sort -----------------------------------------------------------
printf 'pear\napple\nbanana\napple\n' > fruit.txt
printf '10\n9\n100\n2\n' > nums.txt
same "bsort default" "$(ours bsort fruit.txt)" "$(ref sort fruit.txt)"
same "bsort -r reverse" "$(ours bsort -r fruit.txt)" "$(ref sort -r fruit.txt)"
same "bsort -u unique" "$(ours bsort -u fruit.txt)" "$(ref sort -u fruit.txt)"
same "bsort -n numeric" "$(ours bsort -n nums.txt)" "$(ref sort -n nums.txt)"
same "bsort -nr numeric reverse" "$(ours bsort -nr nums.txt)" "$(ref sort -nr nums.txt)"
same "bsort two files" "$(ours bsort fruit.txt nums.txt)" "$(ref sort fruit.txt nums.txt)"
same "bsort standard input" "$(ours bsort < fruit.txt)" "$(ref sort < fruit.txt)"
same "bsort byte order is not locale order" "$(printf 'B\na\n' | "$BIN" bsort)" "$(printf 'B\na\n' | ref env LC_ALL=C sort)"

# --- bfind vs find -------------------------------------------------------------
same "bfind names every path" "$(ours bfind tree | sort)" "$(ref find tree | sort)"
same "bfind -name matches the pattern" "$(ours bfind tree -name '*.txt' | sort)" "$(ref find tree -name '*.txt' | sort)"
same "bfind -type f" "$(ours bfind tree -type f | sort)" "$(ref find tree -type f | sort)"
same "bfind -type d" "$(ours bfind tree -type d | sort)" "$(ref find tree -type d | sort)"
same "bfind -maxdepth 1" "$(ours bfind tree -maxdepth 1 | sort)" "$(ref find tree -maxdepth 1 | sort)"
same "bfind default path is the current directory" "$(cd tree && ours bfind | sort)" "$(cd tree && ref find . | sort)"
same "bfind -type l finds the link" "$(ours bfind listing -type l | sort)" "$(ref find listing -type l | sort)"
same "bfind does not follow a link" "$(ours bfind listing -maxdepth 2 | sort)" "$(ref find listing -maxdepth 2 | sort)"

printf 'conformance: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
