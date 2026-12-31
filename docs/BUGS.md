# Known gaps and limitations

Everything below is a real limit of `blood-linux` v0.1.0 on Blood 0.0.28, observed rather than
assumed. Each entry says what happens today, what a user can do instead, and whether the fix is in
this repository or in Blood. `BLOCKED` means the standard library or the package format does not
offer the call; `OPEN` means it is our own work and a later pass can do it.

The short version: no known crash, data loss or wrong-output bug. The gaps are missing features and
the metadata `std.sys.Stat` does not carry. Since the Phase 0 pass, `bhead`/`btail` stream, take
several files and signed counts, `bmv`/`bcp` take `-i` and `-n`, and every path-taking tool honours
`--`. Since the Phase 1 pass there are nine more tools (`bseq`, `bnl`, `btee`, `btr`, `buniq`,
`bcut`, `brealpath`, `bsort`, `bfind`), `bcp` preserves a file's modification time, and `bmv`
finishes a move across filesystems by copying and then removing the source. Flags that Blood
cannot serve yet (`bls -s`, `btail -f`) are refused with an explanation instead of being ignored.

## BLOCKED by Blood 0.0.28

### B1 — `bstat` cannot show owner, group, access time or block counts

`std.sys.Stat` carries `kind`, `len`, `mode`, `inode`, `inode_hi`, `dev`, `nlink`, `modified` and
`changed`, and `bstat` prints all of them (except the split inode halves). There is no `uid`,
`gid`, `atime`, `blocks` or `block_size` field and no service that returns them.

*Workaround:* `stat(1)` from coreutils for those fields. *Unblocks when:* the fields are added to
`std.sys.Stat` — `statx(2)` already returns them.

### B2 — `bls -s` (blocks) does not exist

Same cause as B1: no block count on the stat record, so the column would have to be invented.
`bls -s` (and `bls --size`/`--blocks`) is refused with
`bls: '-s' needs a block count std.sys.Stat does not carry (see docs/BUGS.md B2)` and exit 2 rather
than printing a wrong number.

### B3 — `bls -F` marks directories, links and executables, but not fifos or sockets

`std.sys.FileKind` is `File | Dir | Symlink | Other`, and a fifo and a socket both answer `Other`.
`-F` therefore prints `/`, `@` and `*` and nothing for the other two, where `ls -F` prints `|` and
`=`. The same coarse kind is why `bls -l` prints `-` as the leading letter for them.

*Unblocks when:* `FileKind` gains `Fifo`, `Socket`, `CharDev`, `BlockDev` (or a `st_mode` type
helper).

### B4 — `buname` reads `/proc` instead of calling `uname(2)`

`uname(2)` is declared in Blood as `std.os.UnameSys`, an `extern service` that only a package with
the `.Ffi` capability may provide. `buname` reads `/proc/sys/kernel/{ostype,osrelease,version}`,
takes the host name from `std.sys.Env.hostname()` (falling back to `/proc/sys/kernel/hostname`),
and reports the build target's CPU for `-m`.

Consequences: without `/proc` (a bare chroot) `-r` and `-v` print `unknown`; there is no `-o`
operating-system field; `-m` is the CPU the binary was built for. The tool never prints a value it
did not read.

*Unblocks when:* a safe std wrapper for `uname(2)` exists, or the project decides to take `.Ffi`
for that single standard-library binding.

### B5 — `bsleep` cannot tell an interrupted sleep from a completed one

`std.sys.Clock.sleep` does not return the remaining time or an `EINTR` indication, so a signal that
cuts the sleep short still exits 0. A script cannot retry what was cut short, the way it can with
`sleep(1)`'s exit status.

*Unblocks when:* the sleep API reports remaining time or an interruption.

### B6 — one executable, twenty subcommands

`package.blood` has one entry point (`blinux.main`), so the build produces one file: there is no
`bls` binary on `PATH`, only `blood-linux bls`.

*A partial answer that ships:* the binary dispatches on `argv[0]` (`std.os.argv0_bytes()`), so a
link named after a tool works — `ln -s blood-linux /usr/local/bin/bls` makes `bls -l /etc` and
`bls --help` behave exactly like `blood-linux bls …`. What is still missing is the build itself
producing twenty files; that needs a package format with more than one entry point.

### B7 — no symlink creation, `chmod` or `chown`

`std.sys.Fs` has no `symlink_at`, `chmod_at` or `chown_at`. That is why there is no `bln`, `bchmod`
or `bchown`, and why `bcp` refuses a symbolic link operand instead of recreating the link.

## OPEN — our own limits

### B8 — `bmv` falls back on any rename failure, not only on `EXDEV`

`bmv` tries `rename(2)` first and, when it fails, copies the file or tree and removes the source, so
a move across filesystems now works instead of exiting 1. The limit is the error itself:
`std.sys.IoError` does not tell `EXDEV` from `EACCES`, so the fallback is attempted whenever the
rename fails and the user sees `bmv: cannot move 'a' to 'b'` (after a `bcp: cannot copy …` line) when
the copy cannot work either.

*Unblocks when:* `std.sys.IoError` carries an errno the tool can compare against `EXDEV`.

### B9 — `bmv`/`bcp` `-i`/`-n` and `-v` wording

`bmv -n a b` and `bcp -n a b` refuse to replace an existing destination (`bmv: not replacing 'b'`,
exit 1 — the move or copy did not happen), and `-i` asks first (`bmv: overwrite 'b'? ` on standard
error, `y`/`Y` to go ahead). Inside a `bcp -r` walk every file is checked too: `-n` skips an
existing file quietly like `cp -n`, `-i` asks per file. Declining inside a tree still exits 0.

The verbose output is ours, not GNU's wording (`removed 'x'`, `copied 'a' -> 'b'`,
`renamed 'a' -> 'b'`, where GNU `cp -v` prints `'a' -> 'b'` without the verb). `brm -rv` now walks
the tree and names each file before its directory, the way `rm -rv` does; `brm -v` on a tree without
`-r` is still the plain refusal.

### B10 — `bcp` preserves times but not directory modes

`copy_file_with` preserves a regular file's permission bits (`CopyMode.Preserve` is the default),
and every copied file and directory now gets the source's modification time through
`std.sys.Fs.set_times(path, .At(t), .At(t))` — the stat record carries `modified` only, so the access
time is stamped from the same value instead of being left alone. A directory created by `bcp -r`
still gets a default mode rather than the source's bits: `std.sys.Fs.make_dir_all` does not take a
mode, and a `create_dir_mode` call that would overlap an existing directory fails `EEXIST`, which
the tool cannot distinguish. A path whose time cannot be written prints
`bcp: cannot preserve the time of 'x'` and the copy still completes.

### B11 — `bcp` copies a link as a refusal, not as a link

See B7: `bcp link dest` exits 1 with `bcp: cannot copy 'link': symbolic links are not followed`.
Inside a `-r` tree the same refusal happens, and the rest of the tree still copies (the command
exits 1 at the end).

### B12 — `bhead`/`btail` flags that are still missing

Lines and bytes, plain and signed counts, several operands, header control and NUL records all
work: `-n N`, `-n -N`, `-n +N`, `-c N`, `-c -N`, `-c +N`, the attached and long forms (`-nN`,
`-n-N`, `--lines=N`), `==> name <==` headers (`-q`, `-v`), and `-z` for NUL-terminated records.
What is still missing is `--follow` (`tail -f`) and `-s` (sleep interval): following a file needs
a polling loop over a clock the tool does not own. `btail -f`, `-F`, `--follow`, `--retry` and
`-s`/`--sleep-interval` are therefore refused with `btail: '-f' needs a polling clock the tool does
not own (see docs/BUGS.md B12)` and exit 2, rather than being ignored.

### B13 — `btail` still reads its whole input

"Streaming" for `btail` means the memory is bounded, not the read: it must see the end of the
input to know what the tail is, so a pipe keeps flowing until the writer is done even though only
the last `N` lines (or bytes) are kept. (`btail -n +N` is the exception: it stops early once the
skipped lines are behind it.) `bhead` stops at its limit, and does cut an endless source off.

### B14 — `bls -l` prints a narrower line than `ls -l`

`bls -l` shows kind letter, mode, size, RFC 3339 mtime and name — no link count, no owner, no
group, and the mtime format is fixed. `-i`, `-h` and `-F` compose on top of it.

### B15 — flags that the tools do not have

Recorded so nobody assumes them: `bls` has no `-s` (B2), `-o`, `-g`, `--time-style`, `-u`, `-c`;
`bcat` has no `-n`, `-A`, `-E`, `-T`; `becho` has no `-e` (escapes are never interpreted); `benv`
has no `-0`; `bstat` has no `--printf`; `brm` has no `-d`; `bwc` has no `-m`, `-L`; `bhead` has no
`--follow`; `bsort` has no `-k`, `-t`, `-f` or `-h` (so no field-keyed or numeric-with-units sort);
`bfind` has `-name`, `-type` and `-maxdepth` only — no `-size`, `-mtime`, `-exec` or `-printf`;
`bcut` has no `--complement` or `--output-delimiter`; `btr` has no `-s`, `-c` or classes such as
`[:alpha:]`; `buniq` has no `-i`; `bnl` has no `-v` or `-i`; `bseq` has no `-w` or `-f`; `btee` holds the whole input in memory, like `tee` does not.

### B16 — `bls` sorts by bytes, never by locale

Deliberate: listings are identical on every machine and in every test. With `LC_ALL=C` this equals
`ls`; under a UTF-8 locale GNU `ls` interleaves case and accents differently.

### B17 — usage errors exit 2, not 1

A missing operand or an unknown flag exits 2 with the usage line on standard error, where coreutils
exits 1. Documented in [DESIGN.md](DESIGN.md) so scripts can branch on it: 0 ok, 1 a path or stream
failed, 2 the command line was wrong.

### B18 — `brm -i` reads standard input one byte at a time

It answers on `y`/`Y` and keeps the file on anything else or on an empty line (end of input).
Since it consumes exactly one byte per prompt, `printf 'y\ny\n' | brm -i a b` works, but a line
with extra text leaves the rest of that line to be read as the next answer. `-f` and `-i` together
behave like `-i`.

### B19 — `bls` colour is opt-in, and there is no `LS_COLORS`

Colour comes from kind alone (directory, link, executable, other), controlled by `--color`,
`NO_COLOR`, `FORCE_COLOR` and `CLICOLOR_FORCE`. `CLICOLOR=0`, `TERM=dumb` and `LS_COLORS` are not
read; `std.sys.ColorMode.is_enabled` would need `std.os.Libc`, which this package does not take.

### B20 — `bls -R` never descends into a symlinked directory

A link is listed and left alone, which is what makes a `loop -> .` cycle terminate. Following it
would need the `(dev, inode)` pair `Stat.file_id` returns to detect the cycle.

## Test-harness limits

### B21 — `MemFs` cannot show mtime order or real permission bits

The in-memory file system Blood's tests provide stamps zero modification times and reports a
uniform mode, so `bls -t` ordering is proved by a synthetic-stat comparator test plus a shell test
that sets a real mtime with `touch -d`, and the `-F` executable `*` mark is proved only on the
native Linux binary, not in the Blood test suite.

### B22 — this development machine on Windows cannot link

`blood check` and `blood lint` run locally; `blood test` and `blood build` need the MSVC C runtime
libraries, which this machine does not have. The whole sequence — check, lint, Blood tests, native
Linux build, shell integration, coreutils conformance — runs on `ubuntu-latest` in CI, and that is
where the release binary comes from.
