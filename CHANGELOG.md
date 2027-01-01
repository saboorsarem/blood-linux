# Changelog

All notable changes to blood-linux are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- Upgraded the pinned Blood toolchain to `0.0.30` (`package.blood`); README, docs, the
  social banner and the Linux CI workflow now reference `0.0.30`. Blood 0.0.30 is a point
  release with no `std`/`pkg` signature changes.

### Added

- **`bseq [-s SEP] [first [step]] last`** — integer sequences in either direction with an optional
  separator; a zero step and a non-numeric operand are reported with exit 1.
- **`bnl [-b a|t|n] [-w WIDTH] [-s SEP] [file]`** — line numbering with `nl`'s column, separator and
  padded blank lines, or every line (`-b a`) or none (`-b n`).
- **`btee [-a] [file...]`** — input to standard output and to each file, appending with `-a`.
- **`btr [-d] set1 [set2]`** — byte translation with `a-z` ranges and `\n`, `\t`, `\r`, `\\`
  escapes; `-d` deletes the set instead.
- **`buniq [-c] [-d] [-u] [file]`** — adjacent-line collapsing with counts, repeats only or singles
  only.
- **`bcut -c LIST | -f LIST [-d CHAR] [file...]`** — byte columns and delimiter-separated fields,
  with ranges, comma lists and open ranges (`3-`).
- **`brealpath [path...]`** — absolute paths with `.` and `..` folded out, resolving through the
  kernel when it can and lexically when a middle component is missing.
- **`bsort [-r] [-n] [-u] [file...]`** — byte-order sorting (never locale), numeric on the leading
  integer with `-n`, reverse and deduplicate.
- **`bfind [path...] [-name GLOB] [-type f|d|l] [-maxdepth N]`** — a tree walk that lists symlinks
  but never follows them, with `*`/`?` name patterns.
- **`bcp` preserves modification times** on every copied file and directory, and reports
  `bcp: cannot preserve the time of 'x'` when a stamp cannot be written.
- **`bmv` finishes a move across filesystems** by copying and removing the source when `rename(2)`
  cannot cross the boundary.
- **`bls -s` and `btail -f`/`--follow`** are refused with the capability they need (block count,
  polling clock) and exit 2 instead of being silently ignored.
- **docs/LIBRARIES.md** — the importable helper modules (`paths`, `args`, `fmt`, `io`, `texttools`,
  `filetools`) with their public functions and capability requirements.

- Logo suite in `assets/`: `logo.svg` lockup, `logo-mark.svg` icon, PNG exports, and a 1280×640
  `social-preview.svg` / `.png` banner (dark plate, blood-red droplet with terminal prompt).
- Centered logo header and restructured README with overview, quick start (release download and
  source build), grouped tool tables, command reference, testing/conformance, documentation links,
  limitations, and roadmap.

## [0.1.0] - 2026-12-30

The first release: pure-Blood 0.0.26 Linux userspace tools, built as one binary with one subcommand per tool.

### Added

- **`bls [-l] [-a] [-h] [-i] [-R] [-t|-S|-r] [--sort=name|time|size] [--color[=auto|never|always]] [path...]`** — lists a directory; `-l` prints mode, size and mtime with `name -> target` for symlinks, `-a` adds dot files plus `.` and `..`, `-h` prints human-readable sizes (`1.5 KiB`) with `-l`, `-i` adds the inode column, `-R` descends into real subdirectories under a `path:` header (never into symlinks), `-t` sorts newest first by mtime, `-S` largest first by size, `-r` reverses the order, `--sort=` is the long form, and `--color` paints directories blue, symlinks cyan and executables green. A file operand is named directly; several operands are separated by a blank line.
- **`bcat [file...]`** — streams file contents chunk by chunk over `std.sys.Fs.open` + `std.sys.Fs.read_some`. With no file operand, or where `-` is named, it copies standard input to standard output through `std.sys.Stdio.read_in`.
- **`becho [-n] [text...]`** — echoes its arguments joined by single spaces; `-n` omits the trailing newline, `--` ends flags, and arguments are printed verbatim.
- **`bstat <file...>`** — prints `file`, `kind`, `size`, `mode` (octal and `-rw-r--r--`), `inode`, `links`, `device`, `mtime` and `ctime` for each path.
- **`bwc [-l] [-w] [-c] [file...]`** — counts lines, words and bytes, per file with a `total` line for several; standard input when no file or `-` is named. Files stream chunk by chunk and a word split across chunks still counts once.
- **`bhead [-n N] [-c N] [file...]` / `btail [-n N] [-c N] [file...]`** — first or last N lines (default 10) or N bytes of a file or standard input, copied byte for byte, streamed: `bhead` stops at its limit, `btail` holds only the retained tail. `-n -N` prints all but the last N lines (`-c -N` bytes), `-n +N` starts at line N (`-c +N` bytes), and several operands get `==> name <==` headers with a blank line between files.
- **`bmkdir [-p] <directory>...`** — creates directories; `-p` makes missing parents and accepts an existing directory.
- **`brmdir <directory>...`** — removes empty directories; a file or a full directory is an error.
- **`btouch <file>...`** — creates an empty file, or sets an existing file's times to now with `std.sys.Fs.set_times`.
- **`brm [-f] [-i] [-r] <path>...`** — removes files; `-f` ignores missing paths, `-i` asks first, `-r` removes directory trees.
- **`bcp [-r] [-i] [-n] <source> <destination>`** — copies a file through `std.sys.Fs.copy_file_with`, or a directory tree step by step with `-r`; a destination that is an existing directory receives the source under its own name, a recursive copy into the tree it is writing is refused, and `-n`/`-i` refuse or ask before replacing an existing destination.
- **`bmv [-i] [-n] <source> <destination>`** — renames a file or directory in one `std.sys.Fs.rename`; a destination directory receives the source under its own name; `-n` refuses to replace (`bmv: not replacing 'b'`, exit 1) and `-i` asks first (`bmv: overwrite 'b'? `).
- **`bdirname <path>...` / `bbasename <path>...`** — the directory part and the last component of each path, following the POSIX rules (`a/b` → `a`, a bare name → `.`, `/a` → `/`; trailing slashes ignored, `/` → `/`).
- **`bls -d` and `-F`** — `-d` names a directory itself instead of its contents; `-F` marks directories `/`, symlinks `@` and executable files `*`.
- **`benv [name...]`** — prints the environment as sorted `NAME=VALUE` lines, or only the names given; exits 1 when none of the named variables is set.
- **`buname [-snrvm] [-a]`** — kernel name, host, release, version and machine; `-a` selects every field.
- **`bsleep <duration>`** — pauses for a decimal number of seconds (`2`, `0.25`, `.5`) with an optional unit suffix (`ms`, `s`, `m`, `h`, `d`: `500ms`, `1.5s`, `2m`, `1h`, `1d`) on `std.time.sleep`.
- **`btrue` / `bfalse`** — exit 0 and exit 1.
- **Invoking a tool by its own name** — with a link such as `ln -s blood-linux bls`, `./bls -l /etc` runs `bls`; the name comes from `argv[0]` (`std.os.argv0_bytes()`), and a binary whose name is not a tool still takes the tool as its first argument.
- **`--version`, `--help` and per-tool `--help`** — the version, the overall usage text, and a usage line plus flag note for each tool.
- **Blood tests** in `src/*_tests.blood` for argument parsing of every flag, size/mode/duration formatting, sorting, the environment filter, standard input, colours, recursion and every tool's output and exit code, using the standard library's in-memory layers.
- **Shell integration tests** in `tests/integration.sh` for every flag and exit code, including permission-denied paths and the measured `bsleep` delay.
- **Coreutils conformance tests** in `tests/conformance.sh` — each tool beside its GNU counterpart (`bls`/`ls`, `bcat`/`cat`, `bwc`/`wc`, `bhead`/`head`, `btail`/`tail`, `becho`/`echo`, `bmkdir`/`mkdir`, `brmdir`/`rmdir`, `btouch`/`touch`, `brm`/`rm`, `bcp`/`cp`, `bmv`/`mv`, `bdirname`/`dirname`, `bbasename`/`basename`) on the same fixtures, compared byte for byte.
- **Linux CI** (`.github/workflows/linux.yml`) on `ubuntu-latest`: `blood check`, `blood lint src/`, `blood test --all-reaching`, a native x86_64 build, the shell integration tests and the coreutils conformance tests.
- **Docs** — `README.md` with examples for every tool, and `docs/DESIGN.md` (dispatch, error model, exit codes, symlink and colour policy, conformance deviations), `docs/ARCHITECTURE.md` (module map), `docs/SYSCALLS.md` (Linux call coverage per tool and what Blood would need to unblock the rest), `docs/BUGS.md` (known gaps with workarounds), `docs/ROADMAP.md` (the phased plan) and `GAP_ANALYSIS.md`.

### Changed

- `bls -l` now prints the size in raw bytes, like `ls(1)`; `-lh` gives the human-readable form.
- `bsleep` accepts fractional seconds and reports a malformed duration as `not a number of seconds`.
- `benv NAME` exits 1 when the variable is unset instead of 0.
- `buname -n` now uses `std.sys.Env.hostname()` first and `/proc/sys/kernel/hostname` only when the service has no name to give.
- **Errors are uniform:** every message reads `tool: reason 'path'` — `bcat: cannot read 'x'`,
  `bls: cannot access 'x'`, `bls: cannot read 'x'`, `bstat: cannot stat 'x'` — and every usage
  error exits 2.

### Hardened

- **`bls` symlinks:** `-l` prints `name -> target`, marks a dangling link `(broken)`, and never
  follows a link — so `-R` cannot loop, even when a link points at its own directory. `--` ends
  flags; relative paths, several operands and unreadable directories are covered by tests.
- **`bcat` streams:** files are read through `std.sys.Fs.open` + `std.sys.Fs.read_some` chunk by
  chunk instead of into memory whole; when the reader closes early the copy stops quietly,
  ended by `SIGPIPE` (status 141) as `cat` is.
  Standard input works with no operand or with `-`, including empty input.
- **`bstat` symlinks:** a symlink reports `kind: symlink` plus a final `target:` line with
  `(missing)` when the target does not exist, and exits 0; field order is fixed.
- **`bsleep` validation:** negative numbers, `NaN`, `inf`, `1e3`, unknown or uppercase suffixes,
  compound forms (`1h30m`), more than nine fraction digits and values above 292 years are all
  rejected with exit 2.
- **`becho`:** empty arguments, embedded newlines, `--`, and repeated `-n` are covered by tests.
- **`bcp` self-copy guard:** a recursive copy whose destination lies inside the source
  (`bcp -r tree tree/sub`) is refused with exit 1 before anything is created, so it cannot walk
  into the tree it is writing.
- **Colour precedence:** `--color=never`/`--color=always` override the environment; `--color=auto`
  honours `NO_COLOR` (which wins), then `FORCE_COLOR` and `CLICOLOR_FORCE`, then whether stdout is
  a terminal.
- **`bhead`/`btail -q`, `-v` and `-z`** — `-q` never prints a `==> name <==` header, `-v` prints one
  even for a single file, and `-z` counts NUL-terminated records instead of newlines (`-z -n 2`,
  `-z -n -1`, `-z -n +2`).
- **`-v` on `brm`, `bcp` and `bmv`** — `removed 'path'`, `copied 'from' -> 'to'` per file, and
  `renamed 'from' -> 'to'`.
- **Per-file `-i` / `-n` inside `bcp -r`** — every file of the tree is checked: `-n` skips an
  existing one quietly, `-i` asks per file.
- **`--` ends flags everywhere:** the tools that take paths and no flags — `bcat`, `bstat`, `btouch`,
  `brmdir`, `bdirname`, `bbasename`, `benv` — share one `operands` helper, so after `--` a name that
  starts with `-` is an operand; `bcp` and `bmv` honour it in their own flag parsers.
- **`bhead`/`btail` stream and take several files:** `bhead` reads chunk by chunk and stops at the `N`th newline or byte
  (`head_span`, `head_stop`), so an endless producer is cut off; `btail` keeps only the last `N`
  lines or bytes (`trim_tail`). On a 30 MB, 4-million-line file peak memory fell from about 62 MB
  to about 2 MB with identical output; `-c N` selects bytes.
- **Tests:** 91 Blood tests, 277 shell integration checks and 144 coreutils conformance checks,
  including a link loop, a 3 MB file compared byte for byte, a 200000-line file for `bhead`/`btail`
  and `-c`, an endless producer cut off by `bhead`, a link named `bls`/`bcat`/`btrue`/`bfalse`,
  permission-denied paths (skipped when run as root), inode and sort-key columns, colour precedence,
  measured fractional and `ms` sleeps, odd file names, symlinks, permission-denied paths and every
  tool's success and error paths.

### Known limits — BLOCKED

- Standalone per-tool binaries: a package has a single entry point.
- `buname` cannot call `uname(2)` itself: Blood 0.0.26 exposes it only as a raw extern service that needs the `.Ffi` capability, which this project does not take.
- `bstat` cannot print an owner, group or access time: `std.sys.Stat` carries none of them.
- `bsleep` cannot report an interrupted sleep: `std.sys.Clock` gives no `EINTR` indication.
- `bls` has no block column (`-s`), `-F` marks fifos and sockets with nothing, and `-R` does not
  descend into a symlinked directory.
- `bhead`/`btail` have no `--follow` or `-s`; `btail` must read to the end of its input (though it keeps only its tail). `bwc` counts newline bytes as lines, like `wc`.
- `bcp` refuses a symbolic link rather than following or recreating it and does not copy modification times; `bmv` is one `rename(2)` and has no cross-filesystem fallback; there is no `bln`, `bchmod` or `bchown` (`std.sys.Fs` exposes no `symlink_at`/`chmod_at`/`chown_at`).
- Colour honours `NO_COLOR`, `FORCE_COLOR` and `CLICOLOR_FORCE`, but not `CLICOLOR=0` or
  `TERM=dumb`.

Each is documented with its exact reason and what Blood would need to unblock it in
`GAP_ANALYSIS.md` and `docs/BUGS.md`, with the calls behind them in `docs/SYSCALLS.md`.

[0.1.0]: https://github.com/saboorsarem/blood-linux/releases/tag/v0.1.0
