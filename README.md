# blood-linux

[![Linux](https://github.com/saboorsarem/blood-linux/actions/workflows/linux.yml/badge.svg)](https://github.com/saboorsarem/blood-linux/actions/workflows/linux.yml)
[![Release](https://img.shields.io/github/v/release/saboorsarem/blood-linux)](https://github.com/saboorsarem/blood-linux/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Pure-Blood Linux userspace tools: small, self-contained command line utilities written for the [Blood](https://github.com/anomalyco/blood) toolchain (0.0.26), with no C, Rust, Electron, TypeScript, Node or AI code in the project.

`blood-linux` is **experimental**. It is a userspace toolbox that reads and writes files and prints information; it does not touch kernel interfaces beyond the ordinary system calls the Blood standard library exposes, and it makes no claim of kernel support.

## Tools

One binary, one subcommand per tool:

| Command | What it does |
| --- | --- |
| `blood-linux bls [-l] [-a] [path...]` | list a directory (sorted), `-l` shows mode, size, mtime, `-a` shows dot files |
| `blood-linux bcat <file...>` | print file contents |
| `blood-linux becho [-n] [text...]` | print text, `-n` omits the newline |
| `blood-linux bstat <file...>` | file kind, size, mode and modification time |
| `blood-linux benv [name...]` | environment variables as `NAME=VALUE`, optionally filtered to the names given |
| `blood-linux buname [-snrvm]` | kernel name, host, release, version and machine (`-a` shows every field) |
| `blood-linux bsleep <seconds>` | pause for a whole number of seconds |
| `blood-linux btrue` / `blood-linux bfalse` | exit 0 / exit 1 |
| `blood-linux --version` / `--help` | version and usage |

Every tool uses the Blood standard library (`std.sys`, `std.os`, `std.time`) directly. There is no foreign function interface and no C shim.

## Build

Install Blood 0.0.26:

```sh
curl -fsSL -o /tmp/install.sh https://raw.githubusercontent.com/anomalyco/blood/v0.0.26/tools/install/install.sh
sh /tmp/install.sh --version 0.0.26
export PATH="$HOME/.blood/bin:$PATH"
```

Then, from the repository root:

```sh
blood check
blood lint src/
blood test --engine vm --all-reaching
blood build -o dist/blood-linux
```

Building needs Clang 16+ and lld, which the toolchain uses as its code generator and linker.

## Tests

- **VM tests** under `src/*_tests.blood` cover argument parsing, number and mode formatting, sorting, the environment filter and every tool's exit code and output. File-system and clock tools run against the standard library's in-memory layers (`std.sys.MemFs`, `std.sys.Clock.Test`, `std.sys.Stdio.Capture`), so the results never depend on the machine.
- **Shell integration tests** live in `tests/integration.sh` and run the built binary against a scratch directory. They check `--version`, `bls` with and without flags, `bcat`, `becho`, `bstat`, `benv`, `buname`, `bsleep` and the exit codes of `btrue`/`bfalse`.

```sh
bash tests/integration.sh dist/blood-linux
```

CI (`.github/workflows/linux.yml`) runs the type check, lint, VM tests, a native Linux x86_64 build and the integration tests on `ubuntu-latest`.

## Design

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the module layout and [GAP_ANALYSIS.md](GAP_ANALYSIS.md) for what Blood 0.0.26 does not expose and what is therefore left out.

## Roadmap

- More coreutils in pure Blood: `mkdir`, `rm`, `cp`, `mv`, `head`, `tail`, `wc`, `find`, `sort`, `tr`.
- Shell utilities: globbing, redirection helpers, simple pipelines over the standard streams.
- Larger Linux tooling built on the same library: process listing, archive inspection, log tailing.
- Standalone binaries for each tool, once the Blood package format supports more than one entry point.

## License

MIT. See [LICENSE](LICENSE).
