# Changelog

All notable changes to blood-linux are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-29

The first release: pure-Blood 0.0.26 Linux userspace tools, built as one binary with one subcommand per tool.

### Added

- **`bls [-l] [-a] [path...]`** — lists a directory sorted byte by byte; `-l` prints mode, size and mtime, `-a` includes dot files; a file operand is named directly.
- **`bcat <file...>`** — prints file contents over `std.sys.Fs.read`, one file after another.
- **`becho [-n] [text...]`** — echoes its arguments joined by single spaces; `-n` omits the trailing newline.
- **`bstat <file...>`** — prints `file`, `kind`, `size`, `mode` (octal and `-rw-r--r--`) and `mtime` for each path.
- **`benv [name...]`** — prints the environment as sorted `NAME=VALUE` lines, optionally narrowed to the names given.
- **`buname [-snrvm]`** — kernel name, host, release, version and machine; `-a` selects every field.
- **`bsleep <seconds>`** — pauses for a whole number of seconds on `std.time.sleep`.
- **`btrue` / `bfalse`** — exit 0 and exit 1.
- **`--version` / `--help`** — the version and the usage text; an unknown subcommand names itself on standard error and exits 2.
- **VM tests** in `src/*_tests.blood` for parsing, formatting, sorting, the environment filter and every tool's output and exit code, using the standard library's in-memory layers.
- **Linux CI** (`.github/workflows/linux.yml`) on `ubuntu-latest`: `blood check`, `blood lint src/`, `blood test --engine vm --all-reaching`, a native x86_64 build and the shell integration tests.
- **Docs** — `README.md`, `docs/ARCHITECTURE.md` and `GAP_ANALYSIS.md`.

### Known limits — BLOCKED

- Standalone per-tool binaries: a package has a single entry point.
- `buname` reads `/proc/sys/kernel/*` instead of `uname(2)`, which `std.os` does not expose.
- `bstat` prints only the fields `std.sys.Stat` carries.
- `bsleep` takes whole seconds only.
- `bcat` does not read standard input.

Each is documented with a design note in `GAP_ANALYSIS.md`.

[0.1.0]: https://github.com/saboorsarem/blood-linux/releases/tag/v0.1.0
