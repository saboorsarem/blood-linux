# Gap analysis

What Blood 0.0.26 does not provide for these tools yet, what `blood-linux` does instead, and what a later version could do. Every item marked **BLOCKED** is a real limit of the standard library or the package format, not a missing feature of the tools.

## BLOCKED — standalone binaries per tool

A Blood package has one entry point (`entry: "blinux.main"`), so `bls`, `bcat` and the rest are subcommands of one `blood-linux` binary rather than nine separate executables.

*Design note:* the binary already receives `argv[0]` through `std.os.args()`. A future version can dispatch on the program name when it ends in `bls`, `bcat`, … so symlinks named after the tools work without a second build.

## BLOCKED — `buname` has no uname(2) syscall it may call

Blood 0.0.26 declares `uname(2)` as the raw extern service `std.os.UnameSys`. A package may declare an `extern service` only with the `.Ffi` capability, and `blood-linux` takes no FFI capability, so the tool cannot make that call itself.

What `buname` reads instead:

| Field | Source |
| --- | --- |
| `-s` kernel name | `/proc/sys/kernel/ostype`, falling back to `Linux` |
| `-n` host name | `std.sys.Env.hostname()` — std's own `uname` binding — then `/proc/sys/kernel/hostname`, then `unknown` |
| `-r` release | `/proc/sys/kernel/osrelease`, falling back to `unknown` |
| `-v` version | `/proc/sys/kernel/version`, falling back to `unknown` |
| `-m` machine | the CPU the binary runs on (`std.os.host_cpu()`): `x86_64` or `aarch64` |

Consequences: without `/proc` (a chroot, an unusual container) `-r` and `-v` print `unknown`; `-a` stands for every field the tool knows and there is no separate OS-name field (`-o`); `-m` reports the build target's CPU, which is what `uname -m` reports for a normal build. The tool never prints a value it did not read.

*Design note:* when the project is willing to take the `.Ffi` capability for a standard-library binding only — no hand-written foreign code — `buname` can call `std.os.UnameSys.uname` directly and drop the `/proc` fallback.

## BLOCKED — `bstat` prints only the fields `std.sys.Stat` carries

`std.sys.Stat` in Blood 0.0.26 has `kind`, `len`, `mode`, `inode`, `inode_hi`, `dev`, `nlink`, `modified` and `changed`. `bstat` prints all of them except the split inode halves.

Missing from the type, so missing from the output:

- **owner and group** (`uid`, `gid`) — no field and no service to read them;
- **access time** (`atime`) — the type carries modification and change times only;
- **block count, block size, filesystem type** — not carried.

*Design note:* the fields would slot into the existing `key: value` output without changing the exit codes. Add them when `std.sys.Stat` carries them.

## BLOCKED — colour policy is local, not `std.sys.ColorMode`

`std.sys.ColorMode.is_enabled` needs `std.os.Libc` for its Windows virtual-terminal path. `bls` implements the same three-way choice in six lines (`--color=always|never|auto`): `always` paints, `never` does not, `auto` paints only when `std.sys.Stdio.is_tty(1)` is true and `NO_COLOR` is empty.

Not honoured: `FORCE_COLOR`, `CLICOLOR_FORCE`, `CLICOLOR`, `TERM=dumb`, and enabling virtual-terminal processing on a legacy Windows console.

## BLOCKED — `bls` extras

Implemented: `-l` (with symlink targets and `(broken)` marks), `-a`, `-h`, `-R` (loop-safe),
`--color`, `--` and multiple paths. Not implemented:

- sort keys (`-t`, `-S`, `-r`), `-d`, `-F`/`--classify`, and the inode (`-i`) and block (`-s`)
  columns;
- `.` and `..` entries — `std.sys.Fs.list` does not report them, and synthesising them would
  need identity and parent-inode reads the service does not offer;
- recursive descent into a symlinked directory (`-R` lists the link and stops). This is the
  safety choice: following links could loop forever, and the link target's identity would need
  the `(dev, inode)` set that `std.sys.Stat.file_id` exists for.

*What would unblock it:* nothing for `-i` — `std.sys.Stat.inode` is already exposed; it is simply
not wired yet. Sort keys and `-F` are pure Blood on top of the current entry read. `.`/`..` need
a list call that reports them, or a way to build their stats.

## BLOCKED — `bsleep` cannot append units

`bsleep` accepts whole or fractional seconds (`2`, `0.25`, `.5`, up to nine fraction digits)
because `std.time` exposes `Duration` constructors (`seconds`, `millis`, `nanos`), so the tool
parses the digits itself and multiplies. Unit suffixes (`500ms`, `1m`) are **not** accepted: the
argument grammar is a plain decimal number of seconds, and the tool exits 2 on anything else.

`std.sys.Clock` also does not report whether the sleep was interrupted, so the exit code cannot
distinguish a completed sleep from an interrupted one.

*Design note:* suffix parsing is pure Blood on top of `Duration`; it was left out to keep
`bsleep`'s grammar the same as `sleep(1)`'s seconds argument. *What would unblock it:* nothing
from std for suffixes; for interruption, a `std.time.sleep` that returns the remaining duration or
an `EINTR` indication.

## Hardened in this pass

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

The Blood 0.0.26 toolchain on Windows needs the MSVC C runtime link libraries to produce executables. On a machine without Visual Studio Build Tools, `blood check` and `blood lint` run, but `blood test` and `blood build` cannot link. The repository's CI runs the full sequence (type check, lint, Blood tests, native Linux build, shell integration tests) on `ubuntu-latest`, and that is where the release binary is built.
