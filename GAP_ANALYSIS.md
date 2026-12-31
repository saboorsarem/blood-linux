# Gap analysis

What Blood 0.0.28 does not provide for these tools yet, what `blood-linux` does instead, and what a later version could do. Every item marked **BLOCKED** is a real limit of the standard library or the package format, not a missing feature of the tools.

## BLOCKED — standalone binaries per tool

A Blood package has one entry point (`entry: "blinux.main"`), so `bls`, `bcat` and the rest are subcommands of one `blood-linux` binary rather than twenty separate executables.

*Design note:* the binary already receives the argument list through `std.os.args()`. A future
version can dispatch on the program name from `std.sys.Process.self_path` when it ends in `bls`,
`bcat`, … so symlinks named after the tools work without a second build.

*What would unblock it:* a `package.blood` that can name more than one entry point, or a build
mode that emits one binary per entry.

## BLOCKED — `buname` has no uname(2) syscall it may call

Blood 0.0.28 declares `uname(2)` as the raw extern service `std.os.UnameSys`. A package may declare an `extern service` only with the `.Ffi` capability, and `blood-linux` takes no FFI capability, so the tool cannot make that call itself.

What `buname` reads instead:

| Field | Source |
| --- | --- |
| `-s` kernel name | `/proc/sys/kernel/ostype`, falling back to `Linux` |
| `-n` host name | `std.sys.Env.hostname()` — std's own `uname` binding — then `/proc/sys/kernel/hostname`, then `unknown` |
| `-r` release | `/proc/sys/kernel/osrelease`, falling back to `unknown` |
| `-v` version | `/proc/sys/kernel/version`, falling back to `unknown` |
| `-m` machine | the CPU the binary runs on (`std.os.host_cpu()`): `x86_64` or `aarch64` |

Consequences: without `/proc` (a chroot, an unusual container) `-r` and `-v` print `unknown`; `-a` stands for every field the tool knows and there is no separate OS-name field (`-o`); `-m` reports the build target's CPU, which is what `uname -m` reports for a normal build. The tool never prints a value it did not read.

*What would unblock it:* either a safe `std` wrapper that calls `uname(2)` without asking the
package for `.Ffi` (the way `std.sys.Env.hostname()` already does internally), or a decision to
take `.Ffi` for that one standard-library binding — no hand-written foreign code. Then `buname`
can call `std.os.UnameSys.uname` directly and drop the `/proc` fallback.

## BLOCKED — `bstat` prints only the fields `std.sys.Stat` carries

`std.sys.Stat` in Blood 0.0.28 has `kind`, `len`, `mode`, `inode`, `inode_hi`, `dev`, `nlink`, `modified` and `changed`. `bstat` prints all of them except the split inode halves.

Missing from the type, so missing from the output:

- **owner and group** (`uid`, `gid`) — no field and no service to read them;
- **access time** (`atime`) — the type carries modification and change times only;
- **block count, block size, filesystem type** — not carried.

*What would unblock it:* `uid`, `gid` and `atime` added to `std.sys.Stat` — the kernel's
`statx(2)` already returns them, and they would slot into the existing `key: value` output
without changing the exit codes.

## BLOCKED — colour policy is local, not `std.sys.ColorMode`

`std.sys.ColorMode.is_enabled` needs `std.os.Libc` for its Windows virtual-terminal path.
`bls` implements the same policy in a few lines (`--color=always|never|auto`), in this precedence:

1. `--color=never` -> no colour; `--color=always` -> colour, whatever the environment says.
2. `--color=auto`: `NO_COLOR` set and non-empty -> no colour (it wins over everything below);
   else `FORCE_COLOR` or `CLICOLOR_FORCE` set to anything but `0` -> colour;
   else colour only when `std.sys.Stdio.is_tty(1)` is true.

Not honoured: `CLICOLOR=0`, `TERM=dumb`, and enabling virtual-terminal processing on a legacy
Windows console. *What would unblock it:* offering `std.sys.ColorMode.is_enabled` without the
`Libc` dependency — the helper only reads `Env`, `Stdio` and `Libc` to reach
`enable_vt_if_console`, which is a no-op on Linux.

## BLOCKED — `bls` extras

Implemented: `-l` (symlink targets, `(broken)` marks), `-a` (dot files plus `.` and `..`), `-h`,
`-i`, `-d`, `-F`, `-R` (loop-safe), `-t`, `-S`, `-r`, `--sort=`, `--reverse`, `--color`, `--` and
multiple paths. Not implemented:

- the block column (`-s`) and owner/group columns (`-o`, `-g`) — `std.sys.Stat` carries no block
  count and no `uid`/`gid`;
- `-F` marks for fifos (`|`) and sockets (`=`) — `std.sys.FileKind` reports both as `Other`;
- recursive descent into a symlinked directory: `-R` lists the link and stops. This is the
  safety choice, and the link target's identity would need the `(dev, inode)` pair
  `std.sys.Stat.file_id` returns.

*What would unblock it:* `-s`/`-o`/`-g` need `std.sys.Stat` to carry blocks and ownership, and
the fifo/socket marks need finer `std.sys.FileKind` variants.

## BLOCKED — `bsleep` cannot report an interrupted sleep

`bsleep` accepts a non-negative decimal number with an optional unit suffix (`ms`, `s`, `m`, `h`,
`d`) and up to nine fraction digits: `2`, `0.25`, `.5`, `500ms`, `1.5s`, `2m`, `1h`, `1d`. The
tool parses the number itself and multiplies by the unit's nanoseconds using `std.time.nanos`.
Anything else exits 2: negatives, `NaN`, `inf`, `1e3`, unknown or uppercase suffixes, compound
forms (`1h30m`), a lone `.`, or a value longer than 292 years.

`std.sys.Clock` does not report whether the sleep was interrupted, so the exit code cannot
distinguish a completed sleep from an interrupted one. *What would unblock it:* a
`std.time.sleep` that returns the remaining duration, or an `EINTR` indication.

## BLOCKED — `bls -s` (blocks) and `-F` marks for fifos and sockets

`std.sys.Stat` carries no block count or block size, so `ls -s` is not offered. `std.sys.FileKind`
is `File | Dir | Symlink | Other`, so `-F` can mark directories (`/`), symlinks (`@`) and
executable files (`*`), but a fifo (`|`) or a socket (`=`) cannot be told from any other `Other`.

*What would unblock it:* a block count field on `std.sys.Stat`, and `Fifo`/`Socket` variants (or a
`statx` mode-type helper) in `std.sys.FileKind`.

## BLOCKED — no symlink creation, `chmod` or `chown`

`std.sys.Fs` exposes no `symlink_at`, `chmod_at` or `chown_at`, so there is no `bln`, `bchmod` or
`bchown`, and `bcp` refuses a symbolic link operand instead of recreating the link it names.

*What would unblock it:* those three functions on `std.sys.Fs`. Access to them on Linux is
`symlinkat(2)`, `fchmodat(2)` and `fchownat(2)`.

## OPEN — our own limits this pass

- `bmv` tries `rename(2)` and otherwise copies and removes the source, so a move across filesystems
  works. `std.sys.IoError` still does not separate `EXDEV` from a permission error, so the fallback
  is attempted on any rename failure and a real failure reports both the copy error and
  `bmv: cannot move …`.
- `bcp` preserves a regular file's permission bits (`CopyMode.Preserve`) and stamps the source
  modification time on every copied file and directory; the access time follows the same value
  because `std.sys.Stat` carries `modified` only, and a directory made by `bcp -r` still gets the
  default mode (`make_dir_all` takes no mode, and a second `create_dir_mode` call fails `EEXIST`).
- `btail` has no `--follow` or `-s` and refuses those flags with an explanation (the polling clock
  is not the tool's); `brm -v` names the tree it removed rather than each file inside it, and the
  `-v` wording (`copied 'a' -> 'b'`) is ours rather than GNU's.
- `bhead`/`btail` take several operands, signed counts and stream: `head` stops at its limit,
  `tail` keeps only its tail (and `-n +N` stops early). `bcat` and `bwc` stream.

`docs/BUGS.md` holds the same list with IDs, consequences and workarounds, `docs/SYSCALLS.md` the
calls behind each entry, and `docs/ROADMAP.md` the order they would be closed in.

## Added in the phase-1 pass

Nine more tools, same dispatch model, same `tool: reason 'path'` errors, same 0/1/2 exit codes,
each with `--help`, Blood tests, integration assertions and a coreutils comparison:

- **`bseq [-s SEP] [first [step]] last`** — integer sequences in either direction, with a
  separator; a zero step and a non-numeric operand are reported and exit 1.
- **`bnl [-b a|t|n] [-w WIDTH] [-s SEP] [file]`** — line numbering that matches `nl`: a right-aligned
  column, a separator, and non-numbered lines padded to the same width.
- **`btee [-a] [file...]`** — the input written to standard output and to every named file,
  appending with `-a`.
- **`btr [-d] set1 [set2]`** — byte translation with `a-z` ranges and `\n`, `\t`, `\r`, `\\`
  escapes, identity-filling a short `set2` and deleting set1 bytes with `-d`.
- **`buniq [-c] [-d] [-u] [file]`** — adjacent-line collapsing with a seven-column count.
- **`bcut -c LIST | -f LIST [-d CHAR] [file...]`** — byte columns and delimiter-separated fields,
  including open ranges (`3-`) and comma lists (`1-3,5`).
- **`brealpath [path...]`** — absolute paths with `.` and `..` folded out; the kernel resolution is
  used when it can answer, and a lexical fold covers a path whose middle components are missing.
- **`bsort [-r] [-n] [-u] [file...]`** — byte-order sorting (never locale), numeric on the leading
  integer with `-n`, reverse and deduplicate.
- **`bfind [path...] [-name GLOB] [-type f|d|l] [-maxdepth N]`** — a directory walk that lists
  symlinks but never follows them, with `*`/`?` name patterns.

Two blocked flags now explain themselves instead of being ignored: `bls -s` (no block count on
`std.sys.Stat`) and `btail -f`/`--follow` (no polling clock) print the capability they need and exit
2. `bcp` preserves modification times, and `bmv` completes a move across filesystems by copying and
removing the source.

The pure helpers behind the tools are documented as an importable surface in
[docs/LIBRARIES.md](docs/LIBRARIES.md): `blinux.paths`, `blinux.args`, `blinux.fmt`, `blinux.io`,
`blinux.texttools` and `blinux.filetools`.

## Added in the pass before it

Seven more tools, same dispatch model, same `tool: reason 'path'` errors and 0/1/2 exit codes:

- **`bwc [-l] [-w] [-c] [file...]`** — lines (newline bytes), word runs and byte counts, per file
  and with a `total` line for several; standard input when no file or `-` is named. Files stream
  through `std.sys.Fs.read_some` chunk by chunk and a word split across two chunks still counts
  once.
- **`bhead [-n N] [file]` / `btail [-n N] [file]`** — first or last N lines (default 10) by byte
  offsets (`head_cut`, `tail_start`), so the bytes are copied unchanged. One file or standard
  input; the whole source is read into memory, and there is no `-c` byte mode.
- **`bmkdir [-p] <dir>...`** — `std.sys.Fs.create_dir_mode` (0755, masked by umask) or
  `make_dir_all` with `-p`.
- **`brmdir <dir>...`** — `std.sys.Fs.remove` after an `lstat` check that the path is a directory,
  so a file is refused and a non-empty directory fails the way the kernel refuses it.
- **`btouch <file>...`** — creates an empty file (`open` with `ReadWriteCreate`), or sets an
  existing path's times with `std.sys.Fs.set_times(path, .Now, .Now)`.
- **`brm [-f] [-i] [-r] <path>...`** — `std.sys.Fs.remove`, or `remove_tree` with `-r`; `-f`
  skips missing paths; `-i` prompts on standard error and reads one byte at a time from standard
  input so several prompts see successive lines.
- **`bls -d` and `-F`** — `-d` names the operand itself (`name_self`), `-F` appends `/`, `@` or
  `*` (`classify_mark`, `classify`) before any ` -> target` suffix.

## Added in the phase-0 finish pass

- **`bhead`/`btail -q` / `-v` / `-z`** — `-q` never prints a `==> name <==` header, `-v` prints one
  even for a single file, `-z` makes NUL the record delimiter. Every counting and slicing helper
  now takes the delimiter as a parameter (`head_stop`, `head_span`, `tail_start`, `trim_tail`,
  `drop_cut`, `count_delims`), so `-z -n 2`, `-z -n -1` and `-z -n +2` work like their newline
  forms.
- **`brm -v`** — prints `removed 'path'` for each path that went; **`bcp -v`** prints
  `copied 'from' -> 'to'` per file; **`bmv -v`** prints `renamed 'from' -> 'to'`.
- **Per-file `-i` / `-n` inside `bcp -r`** — `-n` skips an existing file quietly (as `cp -n` does),
  `-i` asks per file with `bcp: overwrite 'path'? `; the "not replacing" refusal stays for the
  destination named on the command line.
- **Conformance widened** — odd names (spaces, a quote, a leading dash, a hidden name), symlinks
  (including a dangling one), an empty directory, a missing path, and permission-denied files and
  directories, where the runner is not root.

## Added in the phase-0 completion pass

- **Several operands for `bhead`/`btail`** — GNU's `==> name <==` header per file, a blank line
  between files, no header for a source that failed to open, `-` labelled `standard input`, and a
  single operand printed bare. A missing file among several still exits 1 after the rest.
- **Signed counts** — `-n -N` all but the last `N` lines (`-c -N` bytes) with a lag buffer in
  `bhead`, `-n +N` from line `N` (`-c +N` bytes) skipping in `btail`; attached forms (`-n-N`,
  `-c+N`) and `--lines=` / `--bytes=` take the same signs.
- **`bmv -i` / `-n` and `bcp -i` / `-n`** — ask before replacing (`tool: overwrite 'path'? `),
  or refuse with `tool: not replacing 'path'` and exit 1.
- **`--` in every path-taking tool** — `operands` in `src/args.blood` drops the word and stops flag
  parsing, so `bstat -- ./-odd`, `bcp -- -a b`, `btouch -- -f`, `bcat -- -x`, `bmv -- -a -b`,
  `bdirname -- -x` and `benv -- -x` all treat a leading dash as a name.

## Added in the phase-0 pass

- **Streaming `bhead`/`btail`** — `bhead` reads chunk by chunk and stops at the `N`th line or byte
  (`head_span`, `head_stop`), so an endless producer is cut off; `btail` reads chunk by chunk into a
  buffer that keeps only the last `N` lines or bytes (`trim_tail`, `tail_start`). On a 30 MB input
  peak resident memory fell from about 62 MB to about 2 MB, with byte-identical output to GNU
  `head`/`tail`.
- **`-c N` byte mode** for both tools (`-c N`, `-cN`, `--bytes=N`), on files and standard input.
- **`argv[0]` dispatch** — `std.os.argv0_bytes()` gives the exact word the kernel received, so a
  link named after a tool runs that tool: `ln -s blood-linux bls; ./bls -l /etc`. `tool_from_program`
  and `run_program` make the decision testable without an argument table.

## Added in the conformance pass

- **`bcp [-r] <source> <destination>`** — `std.sys.Fs.copy_file_with` for a file, a step-by-step
  walk for a directory tree; a destination directory receives the source under its own name; a
  recursive copy into the source's own tree is refused before anything is created.
- **`bmv <source> <destination>`** — `std.sys.Fs.rename`, with the same destination-directory rule.
- **`bdirname` / `bbasename`** — pure string functions (`dirname_of`, `basename_of`) with the POSIX
  rules for trailing slashes, bare names and root paths.
- **Conformance harness** — `tests/conformance.sh` compares fourteen tools against their GNU
  counterparts on identical fixtures, on `ubuntu-latest` after the integration tests. The
  intentional deviations are listed in `docs/DESIGN.md`.
- **Engineering docs** — `docs/DESIGN.md`, `docs/SYSCALLS.md`, `docs/BUGS.md`, `docs/ROADMAP.md`.

## Closed in this pass

- **`bls -i`** — the inode column, read from `std.sys.Stat.inode`.
- **Sort keys** — `-t` (newest first by mtime), `-S` (largest first by size), `-r` (reverse) and
  the long forms `--sort=name|time|size`, `--reverse`; ties break by name.
- **`.` and `..`** — listed with `-a` (the directory's own stat and its parent's, found by
  `parent_path`), never used as recursion targets.
- **`bsleep` units** — `ms`, `s`, `m`, `h`, `d` with strict validation.
- **`FORCE_COLOR`** — honoured by `--color=auto`, with `NO_COLOR` taking precedence.

## Hardened in the previous pass

- **Symlinks in `bls`** — `std.sys.Fs.read_link` is exposed, so `-l` prints `name -> target`.
  Dangling links are marked `(broken)`; detection resolves the path
  (`std.sys.Fs.resolve`) and tests the result with `std.sys.Fs.exists`, because `resolve` folds a
  missing tail instead of failing.
- **Loop-safe `-R`** — entries are read with `lstat`, so a symlink is never mistaken for a
  directory and `-R` never descends into one. A link loop (`loop -> .`) terminates.
- **Streaming `bcat`** — files are read through `std.sys.Fs.open` +
  `std.sys.Fs.read_some` one chunk at a time instead of `std.sys.Fs.read` into memory, so a large
  file is never held whole. When the reader closes early the copy stops: the process is ended by
  `SIGPIPE` (status 141), exactly as `cat` is, and prints no error.
- **`bstat` symlink detail** — a symlink prints its `target:` line, with `(missing)` when the
  target does not exist, and exits 0.
- **Consistent errors** — every message is `tool: reason 'path'` and every usage error exits 2.

## Implemented since the first cut

- **Standard input for `bcat`** — `std.sys.Stdio.read_in` is exposed, so `bcat` with no file operand, or where `-` is named, copies standard input to standard output one read at a time. Not supported: `-n` numbering, `-A`/`-E`/`-T` display options.
- **`benv` exit status** — with names, `benv` exits 1 when none of them is set, like `printenv`; an unset name prints nothing. Not supported: `-0` NUL-separated output (easy to add), `-i` clearing (blocked: `std.sys.Env` is a read-only service).
- **`becho`** — `-n` and `--`; arguments are printed verbatim and never expanded; the calling shell does the expansion.
- **`btrue` / `bfalse`** — exit 0 and 1, dispatched like every other subcommand.

## Not blocked, deliberately out of scope

- **Locale-aware sorting** — listings sort by bytes so output is identical on every machine and in every test.
- **Kernel features** — `blood-linux` is a userspace toolbox. It does not load modules, create namespaces, or claim any kernel support.

## Verification gaps on the development machine

The Blood 0.0.28 toolchain on Windows needs the MSVC C runtime link libraries to produce executables. On a machine without Visual Studio Build Tools, `blood check` and `blood lint` run, but `blood test` and `blood build` cannot link. The repository's CI runs the full sequence (type check, lint, Blood tests, native Linux build, shell integration tests) on `ubuntu-latest`, and that is where the release binary is built.
