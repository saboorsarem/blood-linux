# blood-linux

[![Linux](https://github.com/saboorsarem/blood-linux/actions/workflows/linux.yml/badge.svg)](https://github.com/saboorsarem/blood-linux/actions/workflows/linux.yml)
[![Release](https://img.shields.io/github/v/release/saboorsarem/blood-linux)](https://github.com/saboorsarem/blood-linux/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![BloodPkg](https://bloodpkg.org/badge/saboorsarem/blood-linux.svg)](https://bloodpkg.org/pkg/saboorsarem/blood-linux/)

Pure-Blood Linux userspace tools: small, self-contained command line utilities written for the [Blood](https://github.com/anomalyco/blood) toolchain (0.0.26), with no C, Rust, Electron, TypeScript, Node, AI or foreign-function code in the project.

`blood-linux` is **experimental**. It is a userspace toolbox that reads and writes files and prints information; it does not touch kernel interfaces beyond the ordinary system calls the Blood standard library exposes, and it makes no claim of kernel support.

## Tools

One binary, one subcommand per tool. `blood-linux <tool> --help` prints that tool's usage.

| Command | What it does |
| --- | --- |
| `blood-linux bls [-l] [-a] [-h] [-i] [-d] [-F] [-R] [-t\|-S\|-r] [--color] [path...]` | list a directory: details, dot files, human sizes, inodes, name a directory itself, classify marks, recursion, sort keys, colour |
| `blood-linux bcat [file...]` | stream files to standard output, or copy standard input when no file is named (`-` also reads standard input) |
| `blood-linux becho [-n] [text...]` | print arguments joined by spaces, `-n` omits the newline |
| `blood-linux bstat <file...>` | kind, size, mode, inode, links, device, mtime and ctime |
| `blood-linux bwc [-l] [-w] [-c] [file...]` | count lines, words and bytes (standard input when no file is named) |
| `blood-linux bhead [-n N] [-c N] [-qvz] [file...]` | print the first N lines (default 10) or the first N bytes, streaming and stopping at the limit; `-n -N` prints all but the last N lines, several files get `==> name <==` headers (`-q` never, `-v` always), `-z` counts NUL-separated records |
| `blood-linux btail [-n N] [-c N] [-qvz] [file...]` | print the last N lines (default 10) or the last N bytes, holding only the tail in memory; `-n +N` starts at line N, headers as for `bhead`, `-z` for NUL records |
| `blood-linux bmkdir [-p] <directory>...` | create directories; `-p` makes missing parents and accepts an existing directory |
| `blood-linux brmdir <directory>...` | remove empty directories |
| `blood-linux btouch <file>...` | create an empty file, or set an existing file's times to now |
| `blood-linux brm [-f] [-i] [-r] [-v] <path>...` | remove files; `-f` ignores missing paths, `-i` asks first, `-r` removes trees, `-v` prints `removed 'path'` |
| `blood-linux bcp [-r] [-i] [-n] [-v] <source> <destination>` | copy a file, or a directory tree with `-r`; a destination directory receives the source under its name; `-n` never replaces, `-i` asks first (per file inside a tree), `-v` names each copy |
| `blood-linux bmv [-i] [-n] [-v] <source> <destination>` | rename a file or directory in one step; a destination directory receives the source under its name; `-n` never replaces, `-i` asks first, `-v` names the rename |
| `blood-linux bdirname <path>...` | the directory part of each path (`a/b` → `a`, `name` → `.`, `/a` → `/`) |
| `blood-linux bbasename <path>...` | the last component of each path (trailing slashes ignored) |
| `blood-linux benv [name...]` | environment as sorted `NAME=VALUE` lines, optionally narrowed to names |
| `blood-linux buname [-snrvm] [-a]` | kernel name, host, release, version and machine |
| `blood-linux bsleep <duration>` | pause for seconds (`2`, `0.25`) or with a unit (`500ms`, `1.5s`, `2m`, `1h`, `1d`) |
| `blood-linux btrue` / `blood-linux bfalse` | exit 0 / exit 1 |
| `blood-linux --version` / `--help` | version and usage |
| a link named after a tool | `ln -s blood-linux bls` and then `./bls -l /etc` runs `bls` with those arguments |

Every tool uses the Blood standard library (`std.sys`, `std.os`, `std.time`) directly. There is no foreign function interface and no C shim.

### Examples

```sh
# list, with details, human sizes, dot files, recursion and colour
blood-linux bls
blood-linux bls -l /etc
blood-linux bls -lh /var/log
blood-linux bls -la
blood-linux bls -R src
blood-linux bls -li /etc              # inode, mode, size, mtime and name
blood-linux bls -S                    # largest first        -t  newest first
blood-linux bls -Sr                   # smallest first       -tr oldest first
blood-linux bls --sort=size /tmp      # long form of a sort key
blood-linux bls --color /tmp          # ANSI colours: blue dirs, cyan links, green executables
blood-linux bls --color=auto /tmp     # colour on a terminal, or with FORCE_COLOR=1

# read files or pipe something in
blood-linux bcat README.md
blood-linux bcat a.txt b.txt
printf 'hi\n' | blood-linux bcat
echo hi | blood-linux bcat - a.txt    # the dash stands for standard input

# print text
blood-linux becho hello world
blood-linux becho -n "no newline"

# count, slice and manage files
blood-linux bwc notes.txt             # lines, words, bytes
blood-linux bwc -l src/*.blood
printf 'a\nb\nc\n' | blood-linux bwc -l
blood-linux bhead -n 5 README.md       # -c 40 takes bytes instead: bhead -c 40 README.md
blood-linux btail -n 20 /var/log/syslog # btail -c 512 for the last 512 bytes
yes | blood-linux bhead -n 1           # stops at the limit instead of reading forever
blood-linux bhead -n -2 log.txt        # all but the last two lines (-c -2: all but 2 bytes)
blood-linux btail -n +50 log.txt       # from line 50 on (-c +50: from byte 50)
blood-linux bhead -n 1 a.txt b.txt     # ==> a.txt <== / ==> b.txt <== headers
blood-linux bmv -n new.txt old.txt     # never replace old.txt; -i asks first
blood-linux bstat -- ./-odd-name.txt   # -- ends flags, so a leading dash is a file name
blood-linux bhead -q -n 1 a.txt b.txt  # -q: no ==> headers, -v: headers even for one file
blood-linux bhead -z -n 2 list.nul     # -z: NUL-terminated records instead of newlines
blood-linux brm -v old.log             # prints removed 'old.log' (bcp -v / bmv -v too)
blood-linux bmkdir -p build/out
blood-linux brmdir build/out
blood-linux btouch stamp.txt          # create, or bump mtime
blood-linux brm old.log               # -f skips missing, -i asks, -r removes trees
blood-linux bcp notes.txt notes.bak   # copy a file; into a directory: bcp a.txt backup/
blood-linux bcp -r src src.bak        # copy a tree (symlinks are refused, not followed)
blood-linux bmv notes.bak archive/    # rename, or move into a directory
blood-linux bdirname /etc/hosts       # /etc
blood-linux bbasename /etc/hosts      # hosts

# inspect a file
blood-linux bstat README.md

# environment
blood-linux benv                      # every variable, sorted
blood-linux benv PATH HOME            # only the names given (exits 1 if none is set)

# kernel and machine
blood-linux buname
blood-linux buname -srm
blood-linux buname -a

# wait and exit codes
blood-linux bsleep 2
blood-linux bsleep 0.25
blood-linux bsleep 500ms              # also 1.5s, 2m, 1h, 1d
blood-linux btrue;  echo $?           # 0
blood-linux bfalse; echo $?           # 1
```

### Flags

`bls`

| Flag | Effect |
| --- | --- |
| `-l`, `--long` | mode, size, mtime and name; symlinks gain ` -> target` |
| `-a`, `--all` | include dot files plus `.` and `..` (and descend into dot directories with `-R`) |
| `-i`, `--inode` | print the inode number as the first column of `-l` |
| `-d`, `--directory` | name a directory itself instead of listing its contents (`bls -d /etc` prints `/etc`) |
| `-F`, `--classify` | append `/` to directories, `@` to symlinks and `*` to executable files |
| `-t` | sort by modification time, newest first |
| `-S` | sort by size, largest first |
| `-r`, `--reverse` | reverse the order |
| `--sort=name\|time\|size` | long form of the sort key (`--sort=name` is the default) |
| `-h`, `--human-readable` | sizes in the shortest unit that fits (`1.5 KiB`) instead of raw bytes; only with `-l` |
| `-R`, `--recursive` | list subdirectories after their parent, each under a `path:` header |
| `--color`, `--color=always\|never\|auto` | ANSI colours; `auto` paints only on a terminal |
| `--` | end of flags: every later argument is a path, even if it starts with `-` |

`bstat` prints one `key: value` line per field, always in this order: `file`, `kind`, `size`,
`mode` (octal and `-rw-r--r--`), `inode`, `links`, `device`, `mtime`, `ctime`. A symlink is
reported as itself (`kind: symlink`) and adds a final `target:` line, with `(missing)` when the
target does not exist. No `user` or `group` line: Blood 0.0.26's `std.sys.Stat` does not carry
them (see `GAP_ANALYSIS.md`).

### Symlinks

`bls` and `bstat` never follow a symbolic link: both read the entry itself (`lstat`).

```sh
bls -l links            # link -> a.txt, broken -> /nowhere-at-all (broken)
bls -R links            # lists the link, never descends into it: a link loop cannot hang it
bstat links/link        # kind: symlink … target: a.txt
bstat links/broken      # kind: symlink … target: /nowhere-at-all (missing), exit 0
bcat links/broken       # bcat cannot read 'links/broken', exit 1
```

Because `-R` descends only into real directories, a link that points at its own parent (or a
pair of links that point at each other) is listed once and left alone.

### Errors

Every failure is one line on standard error: `tool: reason 'path'`.

| Situation | Message | Exit |
| --- | --- | --- |
| missing file for `bcat`, `bwc`, `bhead`, `btail` | `bcat: cannot read 'notes.txt'`, `bwc: cannot read 'notes.txt'` | 1 |
| unreadable file or directory | `bcat: cannot read '/root/secret'`, `bls: cannot read '/root/closed'` | 1 |
| missing path for `bls` or `bstat` | `bls: cannot access 'nope'`, `bstat: cannot stat 'nope'` | 1 |
| `bmkdir` on an existing path | `bmkdir: cannot create directory 'build'` | 1 |
| `brmdir` on a file or full directory | `brmdir: not a directory 'notes.txt'`, `brmdir: cannot remove 'build'` | 1 |
| `btouch` in a missing directory | `btouch: cannot touch 'no/such/f.txt'` | 1 |
| `brm` on a missing path or a directory | `brm: cannot remove 'gone.txt': no such file or directory`, `brm: cannot remove 'build': is a directory` | 1 |
| `bmv -n` / `bcp -n` on an existing destination | `bmv: not replacing 'b.txt'`, `bcp: not replacing 'b.txt'` | 1 |
| `bmv -i` / `bcp -i` answered `n` | `bmv: overwrite 'b.txt'? ` (prompt on standard error, no newline) | 1 |
| `bcp` on a missing source, a directory without `-r`, or a directory into itself | `bcp: cannot copy 'gone': no such file or directory`, `bcp: cannot copy 'src': is a directory (use -r)`, `bcp: cannot copy 'src' into itself ('src/sub')` | 1 |
| `bmv` on a missing source | `bmv: cannot move 'gone': no such file or directory` | 1 |
| `bcp` of a symbolic link | `bcp: cannot copy 'link': symbolic links are not followed` | 1 |
| unknown tool | `blood-linux: unknown tool 'bnope' (try 'blood-linux --help')` | 2 |
| bad duration | `bsleep: 'soon': not a number of seconds` | 2 |
| missing operand or bad flag | `usage: blood-linux bstat <file>...`, `usage: blood-linux bhead [-n N] [-c N] [file]` | 2 |

### Exit codes

| Code | Meaning |
| --- | --- |
| `0` | success (`btrue` too) |
| `1` | a named file or directory could not be read or stat'ed (`bcat`, `bls`, `bstat`), `benv` found none of the names it was given, a stream failed, or `bfalse` |
| `2` | usage error: missing operand, a duration `bsleep` cannot parse, or an unknown tool |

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
blood test --all-reaching
blood build -o dist/blood-linux
dist/blood-linux --version      # blood-linux 0.1.0
```

Building needs Clang 16+ and lld, which the toolchain uses as its code generator and linker.

## Tests

- **Blood tests** under `src/*_tests.blood` cover argument parsing for every flag, size and mode
  formatting, duration parsing (including negatives, words and overflow), sorting, the environment
  filter, symlink targets and broken links, loop-safe recursion, large inputs, and every tool's
  output and exit code. File-system, clock, standard-stream and environment tools run against the
  standard library's in-memory layers (`std.sys.MemFs`, `std.sys.Clock.Test`,
  `std.sys.Stdio.Capture`, `std.sys.Env.Fixed`), so results never depend on the machine.
- **Shell integration tests** in `tests/integration.sh` run the built binary against a scratch
  directory: every flag, colours on and off a pipe, recursion with a link loop, symlinks and
  broken symlinks, stdin (empty and piped), permission-denied paths, a 3 MB file streamed byte for
  byte, an early-closed reader, relative paths, `--`, exit codes and the `bsleep` delay itself.

```sh
bash tests/integration.sh dist/blood-linux
```

- **Invoking by name** — a link named after a tool (`ln -s blood-linux bls`) runs that tool
  directly, in the shell integration tests.
- **Coreutils conformance tests** in `tests/conformance.sh` run each tool beside its GNU
  counterpart (`bls`/`ls`, `bcat`/`cat`, `bwc`/`wc`, `bhead`/`head`, `btail`/`tail`, `becho`/`echo`,
  `bmkdir`/`mkdir`, `brmdir`/`rmdir`, `btouch`/`touch`, `brm`/`rm`, `bcp`/`cp`, `bmv`/`mv`,
  `bdirname`/`dirname`, `bbasename`/`basename`) on the same fixtures and require the same output —
  144 comparisons in all, including odd file names (spaces, a quote, a leading dash, a hidden
  name), symlinks, empty directories and permission-denied paths.
  The places where the output differs on purpose are listed in
  [docs/DESIGN.md](docs/DESIGN.md#conformance-with-coreutils).

```sh
bash tests/integration.sh dist/blood-linux
bash tests/conformance.sh dist/blood-linux
```

CI (`.github/workflows/linux.yml`) runs `blood check`, `blood lint src/`, the Blood tests, a
native Linux x86_64 build, the integration tests and the coreutils conformance tests on
`ubuntu-latest`.

## Limitations

- `buname` reads `/proc/sys/kernel/*` for the kernel name, release and version, and names the
  machine from the CPU the binary runs on; `std.sys.Env.hostname()` supplies the host name. Blood
  0.0.26 exposes `uname(2)` only as a raw extern service that needs the `.Ffi` capability, which
  this project does not take.
- `bstat` prints only the fields `std.sys.Stat` carries — no owner, group, or access time.
- One binary with subcommands only: Blood packages have one entry point. A link named after a tool
  runs that tool (argv[0] dispatch), but the build does not emit twenty files.
- `bsleep` takes a decimal number with an optional `ms`, `s`, `m`, `h` or `d` unit and up to nine
  fraction digits; an interrupted sleep is not reported.
- `bls` has no block column (`-s`), and `-F` marks fifos and sockets with nothing because
  `std.sys.FileKind` folds both into `Other`; `-R` does not descend into a symlinked directory.
- `bwc` counts newline bytes as lines, like `wc`; `bhead`/`btail` accept `-c N` bytes, signed
  counts (`-n -N`, `-n +N`), `-q`/`-v` header control and `-z` NUL records, but no `--follow` or
  `-s`; `btail` must read to the end of its input, though it keeps only the tail.
- `brm -i` reads its answer a byte at a time from standard input; an input that ends before an
  answer is treated as "no".
- `bcp` refuses a symbolic link rather than following or recreating it, does not copy modification
  times, and `bmv` is a single `rename(2)`: moving across two filesystems fails instead of falling
  back to copy-and-delete. `-i`/`-n` check the destination named on the command line and, inside a
  `bcp -r` tree, each file (`-n` skips quietly there, `-i` asks per file). `brm -v` names the tree
  it removed rather than each file in it, and the `-v` wording is our own.
- Colour precedence for `--color=auto`: `NO_COLOR` set and non-empty disables colour and wins over
  `FORCE_COLOR` and `CLICOLOR_FORCE`; either of those set to anything but `0` enables colour; then
  stdout must be a terminal. `--color=never` and `--color=always` override both variables.

The full list, with design notes, is in [GAP_ANALYSIS.md](GAP_ANALYSIS.md) and
[docs/BUGS.md](docs/BUGS.md).

## Design

- [docs/DESIGN.md](docs/DESIGN.md) — the dispatch model, the error model and exit codes, symlink and
  colour policy, conformance with coreutils, and what is pure Blood versus what would need FFI.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — the module layout and capability model.
- [docs/SYSCALLS.md](docs/SYSCALLS.md) — every Linux call each tool stands on, with what Blood
  exposes and what would unblock the rest.
- [docs/BUGS.md](docs/BUGS.md) — the known gaps and limitations, each with a workaround.
- [docs/ROADMAP.md](docs/ROADMAP.md) — the phased plan for the tools and the libraries.

## Roadmap

[docs/ROADMAP.md](docs/ROADMAP.md) has the phases in full. In short: harden the current twenty
tools, then more coreutils-style tools (`brealpath`, `btee`, `bcut`, `bsort`, `buniq`, `btr`,
`bseq`, `bnl`, `bfind`), then lift the pure helpers into importable Blood libraries, and finally
kernel-adjacent work only when Blood gains the capabilities it would need.

## License

MIT. See [LICENSE](LICENSE).
