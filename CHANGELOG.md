# Changelog

All notable changes to blood-linux are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-30

The first release: pure-Blood 0.0.26 Linux userspace tools, built as one binary with one subcommand per tool.

### Added

- **`bls [-l] [-a] [-h] [-R] [--color[=auto|never|always]] [path...]`** — lists a directory sorted byte by byte; `-l` prints mode, size and mtime, `-a` includes dot files, `-h` prints human-readable sizes (`1.5 KiB`) with `-l`, `-R` descends into subdirectories under a `path:` header, and `--color` paints directories blue, symlinks cyan and executables green (`auto` only on a terminal and honours `NO_COLOR`). A file operand is named directly; several operands are separated by a blank line.
- **`bcat [file...]`** — prints file contents over `std.sys.Fs.read`, one file after another. With no file operand, or where `-` is named, it copies standard input to standard output through `std.sys.Stdio.read_in`.
- **`becho [-n] [text...]`** — echoes its arguments joined by single spaces; `-n` omits the trailing newline, `--` ends flags, and arguments are printed verbatim.
- **`bstat <file...>`** — prints `file`, `kind`, `size`, `mode` (octal and `-rw-r--r--`), `inode`, `links`, `device`, `mtime` and `ctime` for each path.
- **`benv [name...]`** — prints the environment as sorted `NAME=VALUE` lines, or only the names given; exits 1 when none of the named variables is set.
- **`buname [-snrvm] [-a]`** — kernel name, host, release, version and machine; `-a` selects every field.
- **`bsleep <seconds>`** — pauses for whole or fractional seconds (`2`, `0.25`, `.5`) on `std.time.sleep`.
- **`btrue` / `bfalse`** — exit 0 and exit 1.
- **`--version`, `--help` and per-tool `--help`** — the version, the overall usage text, and a usage line plus flag note for each tool.
- **Blood tests** in `src/*_tests.blood` for argument parsing of every flag, size/mode/duration formatting, sorting, the environment filter, standard input, colours, recursion and every tool's output and exit code, using the standard library's in-memory layers.
- **Shell integration tests** in `tests/integration.sh` for every flag and exit code, including permission-denied paths and the measured `bsleep` delay.
- **Linux CI** (`.github/workflows/linux.yml`) on `ubuntu-latest`: `blood check`, `blood lint src/`, `blood test --all-reaching`, a native x86_64 build and the shell integration tests.
- **Docs** — `README.md` with examples for every tool, `docs/ARCHITECTURE.md` and `GAP_ANALYSIS.md`.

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
- **`bsleep` validation:** negative numbers, `NaN`, `inf`, `1e3`, unit suffixes, more than nine
  fraction digits and values above 9223372036 seconds are all rejected with exit 2.
- **`becho`:** empty arguments, embedded newlines, `--`, and repeated `-n` are covered by tests.
- **Tests:** 42 Blood tests and 88 shell integration checks, including a link loop, a 3 MB file
  compared byte for byte, permission-denied paths (skipped when run as root) and a measured
  fractional sleep.

### Known limits — BLOCKED

- Standalone per-tool binaries: a package has a single entry point.
- `buname` cannot call `uname(2)` itself: Blood 0.0.26 exposes it only as a raw extern service that needs the `.Ffi` capability, which this project does not take.
- `bstat` cannot print an owner, group or access time: `std.sys.Stat` carries none of them.
- `bsleep` takes a plain decimal number of seconds; no `ms`/`s`/`m` suffixes, and no report of an interrupted sleep.
- `bls` does not print symlink targets, sorting keys, or `.`/`..`.
- Colour honours `NO_COLOR` but not `FORCE_COLOR` or `CLICOLOR_FORCE`.

Each is documented with a design note in `GAP_ANALYSIS.md`.

[0.1.0]: https://github.com/saboorsarem/blood-linux/releases/tag/v0.1.0
