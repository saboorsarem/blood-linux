<p align="center">
  <img src="assets/logo.svg" alt="blood-linux — Pure Blood Linux userspace tools" width="660">
</p>

<p align="center">
  <a href="https://github.com/saboorsarem/blood-linux/actions/workflows/linux.yml"><img src="https://github.com/saboorsarem/blood-linux/actions/workflows/linux.yml/badge.svg" alt="Linux CI"></a>
  <a href="https://github.com/saboorsarem/blood-linux/releases/latest"><img src="https://img.shields.io/github/v/release/saboorsarem/blood-linux" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
  <a href="https://bloodpkg.org/pkg/saboorsarem/blood-linux/"><img src="https://bloodpkg.org/badge/saboorsarem/blood-linux.svg" alt="BloodPkg"></a>
</p>

<p align="center">
  <strong>Pure-Blood Linux userspace tools.</strong><br>
  Twenty-nine small, self-contained command-line utilities in one native binary — written in
  <a href="https://github.com/anomalyco/blood">Blood</a> 0.0.28 with no C, Rust, Electron,
  TypeScript, Node, AI, or foreign-function code.
</p>

> **Project status: experimental (`v0.1.0`).** `blood-linux` is a userspace toolbox that reads,
> writes, and inspects files. It does not touch kernel interfaces beyond the ordinary system calls
> exposed by the Blood standard library and makes no claim of kernel support. See
> [Limitations](#limitations) and [GAP_ANALYSIS.md](GAP_ANALYSIS.md) for the exact scope.

## Contents

- [Overview](#overview)
- [Quick start](#quick-start)
- [Tools](#tools)
- [Usage examples](#usage-examples)
- [Command reference](#command-reference)
- [Testing and conformance](#testing-and-conformance)
- [Design and documentation](#design-and-documentation)
- [Limitations](#limitations)
- [Roadmap](#roadmap)
- [License](#license)

## Overview

`blood-linux` packages twenty-nine coreutils-style tools as subcommands of a single native binary.
Every operation goes through the Blood standard library (`std.sys`, `std.os`, `std.time`) — the
package declares no `.Ffi` capability and no `extern service`, so foreign code is rejected by the
compiler rather than merely avoided by convention.

**Key properties**

- **Pure Blood, zero FFI** — one package, one entry point (`blinux.main`), twenty-nine subcommands.
- **Predictable CLI** — `blood-linux <tool> [args...]`, per-tool `--help`, consistent error format
  (`tool: reason 'path'`) and documented exit codes.
- **Coreutils-compatible where practical** — `tests/conformance.sh` runs 191 side-by-side
  comparisons against GNU coreutils on shared fixtures; intentional differences are documented in
  [docs/DESIGN.md](docs/DESIGN.md#conformance-with-coreutils).
- **Symlink-safe by design** — `bls`, `bstat`, and recursive traversal operate on directory entries
  (`lstat` semantics) and never follow symbolic links.
- **Deterministic tests** — file-system, clock, standard-stream, and environment tools are tested
  against Blood's in-memory layers (`std.sys.MemFs`, `std.sys.Clock.Test`, `std.sys.Stdio.Capture`,
  `std.sys.Env.Fixed`), so results do not depend on the host machine.
- **CI-verified** — GitHub Actions runs type-check, lint, Blood tests, a native Linux x86-64 build,
  shell integration tests, and coreutils conformance tests on every push and pull request.

## Quick start

### Requirements

- **Release binary:** Linux x86-64.
- **Building from source:** Blood 0.0.28 plus Clang 16+ and lld (the Blood toolchain uses them as
  its code generator and linker).

### Download the release

```sh
curl -fsSL -O https://github.com/saboorsarem/blood-linux/releases/download/v0.1.0/blood-linux-x86_64.tar.gz
curl -fsSL -O https://github.com/saboorsarem/blood-linux/releases/download/v0.1.0/SHA256SUMS.txt
sha256sum -c SHA256SUMS.txt
tar -xzf blood-linux-x86_64.tar.gz
./blood-linux-x86_64/blood-linux --version
```

### Build from source

Install Blood 0.0.28:

```sh
curl -fsSL -o /tmp/install.sh https://raw.githubusercontent.com/anomalyco/blood/v0.0.28/tools/install/install.sh
sh /tmp/install.sh --version 0.0.28
export PATH="$HOME/.blood/bin:$PATH"
```

Then, from the repository root:

```sh
blood check
blood lint src/
blood test --all-reaching
blood build -o dist/blood-linux
dist/blood-linux --version      # blood-linux 0.1.0
```

### Install as individual tool names (optional)

A symlink named after a tool dispatches directly to that tool (`argv[0]` dispatch):

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/dist/blood-linux" ~/.local/bin/blood-linux
for tool in bls bcat becho bstat bwc bhead btail benv buname \
            bmkdir brmdir btouch brm bcp bmv bdirname bbasename bsleep btrue bfalse \
            bseq bnl btee btr buniq bcut brealpath bsort bfind; do
  ln -s blood-linux ~/.local/bin/"$tool"
done
bls -l /etc
```

## Tools

Every tool is a subcommand of the same binary. Run `blood-linux <tool> --help` for its usage.

### Inspection and text

| Command | Description |
| --- | --- |
| `blood-linux bls [-l] [-a] [-h] [-i] [-d] [-F] [-R] [-t\|-S\|-r] [--color] [path...]` | List a directory: long format, dot files, human sizes, inodes, directory-as-entry, classify marks, recursion, sort keys, colour. |
| `blood-linux bcat [file...]` | Stream files to standard output, or copy standard input when no file is named (`-` also reads standard input). |
| `blood-linux bwc [-l] [-w] [-c] [file...]` | Count lines, words, and bytes; reads standard input when no file or `-` is named. |
| `blood-linux bhead [-n N] [-c N] [-qvz] [file...]` | Print the first N lines (default 10) or bytes, streaming and stopping at the limit; supports negative/positive offsets, headers, and NUL records. |
| `blood-linux btail [-n N] [-c N] [-qvz] [file...]` | Print the last N lines (default 10) or bytes while retaining only the tail; supports `+N` offsets, headers, and NUL records. |
| `blood-linux bstat <file...>` | Print kind, size, mode, inode, links, device, mtime, and ctime. |
| `blood-linux becho [-n] [text...]` | Print arguments joined by spaces; `-n` omits the trailing newline. |

### Filesystem

| Command | Description |
| --- | --- |
| `blood-linux bmkdir [-p] <directory>...` | Create directories; `-p` creates missing parents and accepts an existing directory. |
| `blood-linux brmdir <directory>...` | Remove empty directories. |
| `blood-linux btouch <file>...` | Create an empty file, or set an existing file's timestamps to now. |
| `blood-linux brm [-f] [-i] [-r] [-v] <path>...` | Remove files; `-f` ignores missing paths, `-i` prompts, `-r` removes trees, `-v` reports removals. |
| `blood-linux bcp [-r] [-i] [-n] [-v] <source> <destination>` | Copy a file, or a directory tree with `-r`; directory destinations receive the source by name. |
| `blood-linux bmv [-i] [-n] [-v] <source> <destination>` | Rename a file or directory in one step; directory destinations receive the source by name. |
| `blood-linux bdirname <path>...` | Directory part of each path (`a/b` → `a`, `name` → `.`, `/a` → `/`). |
| `blood-linux bbasename <path>...` | Last component of each path (trailing slashes ignored). |

### Environment and system

| Command | Description |
| --- | --- |
| `blood-linux benv [name...]` | Environment as sorted `NAME=VALUE` lines, optionally filtered to the given names. |
| `blood-linux buname [-snrvm] [-a]` | Kernel name, host, release, version, and machine. |
| `blood-linux bsleep <duration>` | Sleep for seconds (`2`, `0.25`) or a value with a unit (`500ms`, `1.5s`, `2m`, `1h`, `1d`). |
| `blood-linux btrue` / `blood-linux bfalse` | Exit 0 / exit 1. |
| `blood-linux --version` / `--help` | Version and usage. |

### Text streams

| Command | Description |
| --- | --- |
| `blood-linux bseq [-s SEP] [first [step]] last` | Print the integers from `first` to `last`, stepping by `step`, one per line or joined by `SEP`. |
| `blood-linux bnl [-b a\|t\|n] [-w WIDTH] [-s SEP] [file]` | Number lines: non-empty lines by default (`t`), every line (`a`), none (`n`); `-w` sets the column width, `-s` the separator. |
| `blood-linux btee [-a] [file...]` | Copy standard input to standard output and to each file, appending with `-a`. |
| `blood-linux btr [-d] set1 [set2]` | Translate the bytes of `set1` into `set2` (`a-z` ranges and `\n \t \r \\` escapes), or delete them with `-d`. |
| `blood-linux buniq [-c] [-d] [-u] [file]` | Collapse adjacent repeated lines; `-c` counts them, `-d` keeps only repeats, `-u` only singles. |
| `blood-linux bcut -c LIST \| -f LIST [-d CHAR] [file...]` | Keep byte columns (`-c 1-5,8`, `3-`) or delimiter-separated fields (`-f 2,4 -d :`). |
| `blood-linux bsort [-r] [-n] [-u] [file...]` | Sort lines byte by byte, the same on every machine; `-n` compares the leading integer, `-r` reverses, `-u` deduplicates. |
| `blood-linux brealpath [path...]` | Print each path absolute with `.` and `..` folded out. |
| `blood-linux bfind [path...] [-name GLOB] [-type f\|d\|l] [-maxdepth N]` | Print every matching path; symlinks are never followed. |

## Usage examples

### Listing and inspection

```sh
blood-linux bls
blood-linux bls -l /etc
blood-linux bls -lh /var/log
blood-linux bls -la
blood-linux bls -R src
blood-linux bls -li /etc              # inode, mode, size, mtime, and name
blood-linux bls -S                    # largest first        -t  newest first
blood-linux bls -Sr                   # smallest first       -tr oldest first
blood-linux bls --sort=size /tmp      # long form of a sort key
blood-linux bls --color /tmp          # blue dirs, cyan links, green executables
blood-linux bls --color=auto /tmp     # colour on a terminal, or with FORCE_COLOR=1
```

### Reading, counting, and slicing

```sh
blood-linux bcat README.md
blood-linux bcat a.txt b.txt
printf 'hi\n' | blood-linux bcat
echo hi | blood-linux bcat - a.txt    # the dash stands for standard input

blood-linux becho hello world
blood-linux becho -n "no newline"

blood-linux bwc notes.txt             # lines, words, bytes
blood-linux bwc -l src/*.blood
printf 'a\nb\nc\n' | blood-linux bwc -l

blood-linux bhead -n 5 README.md
blood-linux bhead -c 40 README.md
blood-linux btail -n 20 /var/log/syslog
blood-linux btail -c 512 /var/log/syslog
yes | blood-linux bhead -n 1           # stops at the limit instead of reading forever
blood-linux bhead -n -2 log.txt        # all but the last two lines (-c -2: all but 2 bytes)
blood-linux btail -n +50 log.txt       # from line 50 on (-c +50: from byte 50)
blood-linux bhead -n 1 a.txt b.txt     # ==> a.txt <== / ==> b.txt <== headers
blood-linux bhead -q -n 1 a.txt b.txt  # -q: no headers, -v: headers even for one file
blood-linux bhead -z -n 2 list.nul     # -z: NUL-terminated records instead of newlines
```

### File management

```sh
blood-linux bmkdir -p build/out
blood-linux brmdir build/out
blood-linux btouch stamp.txt           # create, or bump mtime
blood-linux bstat README.md
blood-linux bstat -- ./-odd-name.txt   # -- ends flags, so a leading dash is a file name

blood-linux bcp notes.txt notes.bak    # copy a file; into a directory: bcp a.txt backup/
blood-linux bcp -r src src.bak         # copy a tree (symlinks are refused, not followed)
blood-linux bmv notes.bak archive/     # rename, or move into a directory
blood-linux bmv -n new.txt old.txt     # never replace old.txt; -i asks first
blood-linux brm old.log                # -f skips missing, -i asks, -r removes trees
blood-linux brm -v old.log             # prints removed 'old.log' (bcp -v / bmv -v too)
```

### Text processing

```sh
blood-linux bseq 5                      # 1 2 3 4 5, one per line
blood-linux bseq -s , 2 2 8             # 2,4,6,8
blood-linux bseq 3 1                    # 3 2 1

blood-linux bnl notes.txt               # number the non-empty lines
blood-linux bnl -b a -w 3 notes.txt     # number every line in a narrow column
cat notes.txt | blood-linux bnl         # no file reads standard input

printf 'hello\n' | blood-linux btr a-z A-Z   # HELLO
printf 'a b\n' | blood-linux btr -d ' '      # ab

blood-linux buniq sorted.txt            # collapse adjacent repeats
blood-linux buniq -c sorted.txt         # 3 repeated
blood-linux buniq -d sorted.txt         # only the repeated lines

blood-linux bcut -c 1-8 notes.txt       # first eight columns
blood-linux bcut -f 1,3 -d : /etc/passwd

blood-linux bsort words.txt             # byte order, not locale order
blood-linux bsort -n sizes.txt          # numeric on the leading integer
blood-linux bsort -u words.txt          # deduplicate

printf 'done\n' | blood-linux btee log.txt     # tee for everything you print

blood-linux brealpath ./src/../src      # /home/you/proj/src
blood-linux bfind . -name '*.blood'     # every Blood source under .
blood-linux bfind src -type d           # only directories
blood-linux bfind src -type f -maxdepth 1
```

### Environment, kernel, and timing

```sh
blood-linux benv                       # every variable, sorted
blood-linux benv PATH HOME             # only the names given (exits 1 if none is set)

blood-linux buname
blood-linux buname -srm
blood-linux buname -a

blood-linux bsleep 2
blood-linux bsleep 0.25
blood-linux bsleep 500ms               # also 1.5s, 2m, 1h, 1d

blood-linux btrue;  echo $?            # 0
blood-linux bfalse; echo $?            # 1
```

### Invoking a tool by name

```sh
ln -s blood-linux bls
./bls -l /etc
```

## Command reference

### `bls` flags

| Flag | Effect |
| --- | --- |
| `-l`, `--long` | Mode, size, mtime, and name; symlinks gain ` -> target`. |
| `-a`, `--all` | Include dot files plus `.` and `..` (and descend into dot directories with `-R`). |
| `-i`, `--inode` | Print the inode number as the first column of `-l`. |
| `-d`, `--directory` | Name a directory itself instead of listing its contents (`bls -d /etc` prints `/etc`). |
| `-F`, `--classify` | Append `/` to directories, `@` to symlinks, and `*` to executable files. |
| `-t` | Sort by modification time, newest first. |
| `-S` | Sort by size, largest first. |
| `-r`, `--reverse` | Reverse the order. |
| `--sort=name\|time\|size` | Long form of the sort key (`--sort=name` is the default). |
| `-h`, `--human-readable` | Sizes in the shortest unit that fits (`1.5 KiB`) instead of raw bytes; only with `-l`. |
| `-R`, `--recursive` | List subdirectories after their parent, each under a `path:` header. |
| `--color`, `--color=always\|never\|auto` | ANSI colours; `auto` paints only on a terminal. |
| `--` | End of flags: every later argument is a path, even if it starts with `-`. |

### `bstat` output

`bstat` prints one `key: value` line per field, always in this order: `file`, `kind`, `size`,
`mode` (octal and symbolic), `inode`, `links`, `device`, `mtime`, `ctime`. A symlink is reported
as itself (`kind: symlink`) with a final `target:` line, adding `(missing)` when the target does
not exist. There is no `user` or `group` line: Blood 0.0.28's `std.sys.Stat` does not carry them
(see [GAP_ANALYSIS.md](GAP_ANALYSIS.md)).

### Symlink policy

`bls` and `bstat` never follow a symbolic link; both read the directory entry itself (`lstat`).

```sh
bls -l links            # link -> a.txt, broken -> /nowhere-at-all (broken)
bls -R links            # lists the link, never descends into it: a link loop cannot hang it
bstat links/link        # kind: symlink … target: a.txt
bstat links/broken      # kind: symlink … target: /nowhere-at-all (missing), exit 0
bcat links/broken       # bcat cannot read 'links/broken', exit 1
```

Because `-R` descends only into real directories, a link that points at its own parent (or a pair
of links that point at each other) is listed once and left alone.

### Errors and exit codes

Every failure is one line on standard error in the form `tool: reason 'path'`.

| Situation | Message | Exit |
| --- | --- | --- |
| Missing file for `bcat`, `bwc`, `bhead`, `btail` | `bcat: cannot read 'notes.txt'`, `bwc: cannot read 'notes.txt'` | 1 |
| Unreadable file or directory | `bcat: cannot read '/root/secret'`, `bls: cannot read '/root/closed'` | 1 |
| Missing path for `bls` or `bstat` | `bls: cannot access 'nope'`, `bstat: cannot stat 'nope'` | 1 |
| `bmkdir` on an existing path | `bmkdir: cannot create directory 'build'` | 1 |
| `brmdir` on a file or full directory | `brmdir: not a directory 'notes.txt'`, `brmdir: cannot remove 'build'` | 1 |
| `btouch` in a missing directory | `btouch: cannot touch 'no/such/f.txt'` | 1 |
| `brm` on a missing path or a directory | `brm: cannot remove 'gone.txt': no such file or directory`, `brm: cannot remove 'build': is a directory` | 1 |
| `bmv -n` / `bcp -n` on an existing destination | `bmv: not replacing 'b.txt'`, `bcp: not replacing 'b.txt'` | 1 |
| `bmv -i` / `bcp -i` answered `n` | `bmv: overwrite 'b.txt'? ` (prompt on stderr, no newline) | 1 |
| `bcp` missing source, directory without `-r`, or directory into itself | `bcp: cannot copy 'gone': no such file or directory`, `bcp: cannot copy 'src': is a directory (use -r)`, `bcp: cannot copy 'src' into itself ('src/sub')` | 1 |
| `bmv` on a missing source | `bmv: cannot move 'gone': no such file or directory` | 1 |
| `bcp` of a symbolic link | `bcp: cannot copy 'link': symbolic links are not followed` | 1 |
| Unknown tool | `blood-linux: unknown tool 'bnope' (try 'blood-linux --help')` | 2 |
| Bad duration | `bsleep: 'soon': not a number of seconds` | 2 |
| Missing operand or bad flag | `usage: blood-linux bstat <file>...`, `usage: blood-linux bhead [-n N] [-c N] [file]` | 2 |

| Code | Meaning |
| --- | --- |
| `0` | Success (`btrue` too). |
| `1` | A named file or directory could not be read or stat'ed (`bcat`, `bls`, `bstat`), `benv` found none of the requested names, a stream failed, or `bfalse`. |
| `2` | Usage error: missing operand, an unparsable `bsleep` duration, or an unknown tool. |

## Testing and conformance

- **Blood tests** (`src/*_tests.blood`) cover argument parsing for every flag, size and mode
  formatting, duration parsing (including negatives, words, and overflow), sorting, environment
  filtering, symlink targets and broken links, loop-safe recursion, large inputs, and every tool's
  output and exit code. File-system, clock, stream, and environment tools run against Blood's
  in-memory layers (`std.sys.MemFs`, `std.sys.Clock.Test`, `std.sys.Stdio.Capture`,
  `std.sys.Env.Fixed`).
- **Shell integration tests** (`tests/integration.sh`) run the built binary against a scratch
  directory: every flag, colour on and off a pipe, recursion with a link loop, symlinks and broken
  symlinks, stdin, permission-denied paths, a 3 MB streamed file, an early-closed reader, relative
  paths, `--`, exit codes, `bsleep`, and invocation by tool name.
- **Coreutils conformance tests** (`tests/conformance.sh`) run each tool beside its GNU counterpart
  (`bls`/`ls`, `bcat`/`cat`, `bwc`/`wc`, `bhead`/`head`, `btail`/`tail`, `becho`/`echo`,
  `bmkdir`/`mkdir`, `brmdir`/`rmdir`, `btouch`/`touch`, `brm`/`rm`, `bcp`/`cp`, `bmv`/`mv`,
  `bdirname`/`dirname`, `bbasename`/`basename`, `bseq`/`seq`, `bnl`/`nl`, `btee`/`tee`, `btr`/`tr`,
  `buniq`/`uniq`, `bcut`/`cut`, `bsort`/`sort`, `bfind`/`find`, `brealpath`/`realpath`) on identical
  fixtures and require matching output — **191 comparisons** covering odd file names (spaces, quotes,
  leading dashes, hidden names),
  symlinks, empty directories, and permission-denied paths. Intentional deviations are listed in
  [docs/DESIGN.md](docs/DESIGN.md#conformance-with-coreutils).

```sh
bash tests/integration.sh dist/blood-linux
bash tests/conformance.sh dist/blood-linux
```

CI (`.github/workflows/linux.yml`) runs `blood check`, `blood lint src/`, the Blood tests, a native
Linux x86-64 build, the integration tests, and the coreutils conformance tests on `ubuntu-latest`.

## Design and documentation

- [docs/LIBRARIES.md](docs/LIBRARIES.md) — the importable helper modules (`paths`, `args`, `fmt`,
  `io`, `filetools`, `texttools`) and how another Blood project uses them.
- [docs/DESIGN.md](docs/DESIGN.md) — dispatch model, error model and exit codes, symlink and colour
  policy, coreutils conformance, and pure Blood versus FFI boundaries.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — module layout and capability model.
- [docs/SYSCALLS.md](docs/SYSCALLS.md) — every Linux call each tool relies on, what Blood exposes,
  and what would unblock the rest.
- [docs/BUGS.md](docs/BUGS.md) — known gaps and limitations with workarounds.
- [docs/ROADMAP.md](docs/ROADMAP.md) — phased plan for tools and libraries.
- [GAP_ANALYSIS.md](GAP_ANALYSIS.md) — full capability gap analysis.
- [CHANGELOG.md](CHANGELOG.md) — release history.

## Limitations

- `buname` reads `/proc/sys/kernel/*` for kernel name, release, and version, and names the machine
  from the CPU the binary runs on; `std.sys.Env.hostname()` supplies the host name. Blood 0.0.28
  exposes `uname(2)` only as a raw extern service requiring the `.Ffi` capability, which this
  project does not take.
- `bstat` prints only the fields `std.sys.Stat` carries — no owner, group, or access time.
- One binary with subcommands only: Blood packages have one entry point. A link named after a tool
  runs that tool (`argv[0]` dispatch), but the build does not emit twenty-nine files.
- `bsleep` takes a decimal number with an optional `ms`, `s`, `m`, `h`, or `d` unit and up to nine
  fraction digits; an interrupted sleep is not reported.
- `bls` has no block column (`-s`), and `-F` marks FIFOs and sockets with nothing because
  `std.sys.FileKind` folds both into `Other`; `-R` does not descend into a symlinked directory.
- `bwc` counts newline bytes as lines, like `wc`. `bhead`/`btail` support `-c N` bytes, signed
  counts (`-n -N`, `-n +N`), `-q`/`-v` header control, and `-z` NUL records, but no `--follow` or
  `-s`; `btail` must read to the end of its input, though it retains only the tail.
- `brm -i` reads its answer a byte at a time from standard input; input that ends before an answer
  is treated as "no".
- `bcp` refuses symbolic links rather than following or recreating them, preserves a file's
  modification time, and falls back to copy-then-delete when `rename(2)` cannot cross a filesystem
  boundary. `-i`/`-n` check the destination named on the command line and, inside a `bcp -r` tree,
  each file (`-n` skips quietly there, `-i` asks per file). `brm -rv` names every file it removes,
  before the directory that held it, and the `-v` wording is project-specific.
- `bls -s` and `btail -f`/`--follow` are refused with an explanation and exit 2 rather than ignored:
  the block count is not on `std.sys.Stat` and following a file needs a polling clock the tool does
  not own.
- `bsort` sorts bytes, never a locale collation, and compares the leading integer under `-n`;
  `bfind` walks real directories only (symlinks are listed, never followed) and has `-name`,
  `-type` and `-maxdepth` rather than the whole GNU `find` expression language.
- Colour precedence for `--color=auto`: `NO_COLOR` set and non-empty disables colour and wins over
  `FORCE_COLOR` and `CLICOLOR_FORCE`; either of those set to anything but `0` enables colour; then
  stdout must be a terminal. `--color=never` and `--color=always` override both variables.

The full list, with design notes, is in [GAP_ANALYSIS.md](GAP_ANALYSIS.md) and
[docs/BUGS.md](docs/BUGS.md).

## Roadmap

[docs/ROADMAP.md](docs/ROADMAP.md) contains the full phases. In short: the twenty-nine tools are
shipped (the text family `bseq`, `bnl`, `btee`, `btr`, `buniq`, `bcut`, `bsort`, `bfind` and
`brealpath` landed on top of the original twenty); the pure helpers are importable libraries
documented in [docs/LIBRARIES.md](docs/LIBRARIES.md); and kernel-adjacent work waits until Blood
gains the required capabilities.

## License

MIT © 2026 Saboor Sarem. See [LICENSE](LICENSE).
