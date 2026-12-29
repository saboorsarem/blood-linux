# Design

`blood-linux` is a small userspace toolbox written in pure Blood 0.0.26: one package, one binary,
twenty subcommands, no foreign code. This document explains the model the code follows. The module
map lives in [ARCHITECTURE.md](ARCHITECTURE.md), the Linux calls each tool needs in
[SYSCALLS.md](SYSCALLS.md), the known limits in [BUGS.md](BUGS.md) and the plan in
[ROADMAP.md](ROADMAP.md).

## Single binary, one entry point

`package.blood` names one entry point, `blinux.main`. `std.os.args()` gives the whole argument list,
and the first word selects the tool:

```
blood-linux <tool> [tool arguments...]
blood-linux --version | --help
blood-linux            (prints the tool list, exits 0)
```

`run` splits off the tool name and hands the rest to `dispatch`, which is a flat chain of
`if tool == "…" { return cmd_…(rest) }` tests over the `TOOLS` array. `is_tool` decides whether a
leading `--help` should print one tool's usage or the whole list. Two consequences are worth
stating because everything else follows from them:

- **No shared mutable state.** Each `cmd_*` receives only its arguments, reads its inputs through
  services and returns a `u8` exit code. There is no global option table, no environment-driven
  configuration beyond `NO_COLOR`/`FORCE_COLOR`/`CLICOLOR_FORCE`, and no configuration files.
- **Each tool parses its own flags.** `src/args.blood` holds the parsers (`parse_ls_args`,
  `parse_wc_args`, `parse_lines_args`, `parse_mkdir_args`, `parse_rm_args`) as pure functions that
  take a `[str]` and return a small record; `bcp`, `bmv`, `bdirname`, `bbasename` and `becho` parse
  inline in their own module because their grammar is a flag and two operands. A parser never
  aborts: the command decides what to print and what to return.

The package names no `.Ffi` capability and no `extern service`, so the compiler refuses any direct
syscall declaration. Everything goes through `std.sys` (file system, environment, standard streams,
clock), `std.os` (`args`, `environ_bytes`, `host_cpu`) and `std.time`. If a Linux call has no safe
wrapper there, the tool prints what the library does expose and the gap is recorded in
[SYSCALLS.md](SYSCALLS.md) rather than worked around with foreign code.

## Capabilities

`main` provides the machine layer once:

```blood
provide { std.sys.Host } {
    let args = std.os.args()
    run(args)
}
```

`std.sys.Host` bundles the services a tool may ask for, and every function declares exactly what it
uses: `cmd_ls` needs `std.sys.Fs`, `std.sys.Env` and `std.sys.Stdio`; `cmd_sleep` needs
`std.sys.Stdio` and `std.sys.Clock`; `cmd_cp` needs `std.sys.Fs` and `std.sys.Stdio`. The checker
rejects a call to a service the enclosing function does not hold, which is what makes the tests
deterministic: they `provide` `std.sys.MemFs`, `std.sys.Stdio.Capture`, `std.sys.Env.Fixed` or
`std.sys.Clock.Test` and the same tool code runs against memory.

## Error model

One shape, on standard error, one line:

```
tool: reason 'path'
```

- the name of the tool that failed (`bcp:`, `brmdir:`, `bcat:`), never `blood-linux:` except for an
  unknown subcommand;
- a lower-case reason in plain English that says what was attempted
  (`cannot copy`, `cannot remove`, `no such file or directory`, `is a directory`);
- the offending path, or the flag, in single quotes (`'…'`);
- no ANSI colour, no trailing context, nothing printed to standard output on failure.

Errors from several operands are all printed; the tool keeps going through its operand list and
returns 1 at the end (`brm a b c` reports each miss). A usage error — no operand, an unknown flag,
an unparseable duration — prints the one-line usage and returns 2 instead.

| Code | Meaning |
| --- | --- |
| `0` | success |
| `1` | a named path could not be read, stat'ed, created or removed, or a stream failed (`benv` also returns 1 when none of its names is set, `bfalse` always does) |
| `2` | usage error: missing or extra operand, unknown flag, an argument the parser refused |

## Tool families

| Family | Tools | Module | Notes |
| --- | --- | --- | --- |
| listing | `bls`, `bstat` | `ls.blood`, `stat.blood` | `lstat` only, never follows a link |
| content | `bcat`, `bwc`, `bhead`, `btail` | `cat.blood`, `wc.blood`, `head.blood` | each reads standard input when no file is given |
| text | `becho` | `echo.blood` | prints its arguments verbatim |
| filesystem | `bmkdir`, `brmdir`, `btouch`, `brm`, `bcp`, `bmv` | `fsops.blood`, `moveops.blood` | `bcp -r` walks a tree itself |
| path | `bdirname`, `bbasename` | `paths.blood` | pure string functions, no I/O |
| system | `benv`, `buname`, `bsleep`, `btrue`, `bfalse` | `env.blood`, `uname.blood`, `sleep.blood` | `buname` reads `/proc`, see SYSCALLS.md |

## Symlink policy

The tools never follow a symbolic link to do something to it or through it:

- `bls` lists entries with `std.sys.Fs.lstat`, prints `name -> target` for a link with `-l`, marks
  a dangling one `(broken)`, and `-R` never descends into a link (so a `loop -> .` cycle ends).
- `bstat` reports the link itself and adds a `target:` line, `(missing)` when it dangles.
- `brm` unlinks the link, never its target; `brm -r` uses `remove_tree`, which is link-safe.
- `bcp` refuses a symbolic link operand outright: copying the file a link names would be a
  follow, and copying the link itself would need `symlink(2)`, which `std.sys.Fs` does not expose.
- `bmv` renames the link as an entry, like `mv` does (a rename is not a follow).

## Reading and memory

- `bcat` streams: `std.sys.Fs.open` then `std.sys.Fs.read_some` chunk by chunk, so a large file is
  never held whole. When the reader closes the pipe early the copy stops without an error, the
  way `cat` ends under `SIGPIPE`.
- `bwc` streams too: `wc_feed` counts lines, word runs and bytes per chunk, and a word split
  across two chunks is counted once (`WcCount.in_word` carries the state).
- `bhead`/`btail` read the whole source into memory and then cut it by byte offsets (`head_cut`,
  `tail_start`); that keeps the bytes untouched and is fine for the sizes users have piped into
  them, but it is a bounded read, not a streaming one.
- `bls -l` stats each entry once, and only the fields `std.sys.Stat` carries.

## Colour

Colour is opt-in and resolved once per run by `color_enabled`: `NO_COLOR` (set and non-empty) wins
over everything; otherwise `FORCE_COLOR` or `CLICOLOR_FORCE` set to anything but `0` forces colour;
otherwise colour only when standard output is a terminal. `--color=always` and `--color=never`
override the environment. Piped output therefore never carries escapes, and a test can force them
with `FORCE_COLOR=1`.

## Conformance with coreutils

`tests/conformance.sh` runs our tool and the GNU tool on the same fixtures and demands the same
stdout, or the same exit status where the output is a message. It runs on `ubuntu-latest` in CI
after the shell integration tests. Output that differs on purpose, and why:

| Where | `blood-linux` | coreutils | Why |
| --- | --- | --- | --- |
| usage errors | exit `2` | exit `1` | exit 2 is reserved for a usage mistake so scripts can tell it from a failed operand |
| `bls -l` | mode string, size, ISO-8601 mtime, name | mode, links, owner, group, size, date, name | `std.sys.Stat` carries no `uid`/`gid`, so those columns cannot exist (BLOCKED) |
| `bls -l` time | RFC 3339 with fraction | `Mon DD HH:MM` | one format instead of `--time-style` variants |
| `bls` sort | always byte order | locale order | identical output on every machine |
| `bwc` padding | fixed eight-column numbers | width depends on the file size | only the numbers are compared |
| `bwc` total row | `total` as the name | `total` | matches |
| `bstat` | `key: value` lines | none (`stat` prints a different block) | easier to read and to assert on |
| `benv` | sorted `NAME=VALUE` | insertion order | diffable output |
| `buname -m` | build target CPU | `uname(2)` machine | no `uname(2)` call without FFI (BLOCKED) |
| `brmdir` on a file | `brmdir: cannot remove 'f': not a directory` | `rmdir: failed to remove 'f': Not a directory` | the shared error shape |
| `bcp` of a symlink | refused | copies the target's bytes | the no-follow policy |
| `bbasename a/b c/d` | two lines, one per path | `b`, the second operand read as a suffix | every `b*` path tool takes a list of paths and prints one line each |

Everything else — `bcat`, the numbers `bwc` counts, `bhead`/`btail` byte-for-byte, the short forms
`bls`, `bls -a`, `bls -F`, `bls -d`, `becho`, `bdirname`, `bbasename`, and the success/failure status
of `bmkdir`, `brmdir`, `btouch`, `brm`, `bcp`, `bmv` — matches GNU coreutils with `LC_ALL=C`.

## Testing strategy

- **Blood unit tests** (`src/*_tests.blood`, 74 tests) run the `cmd_*` functions against
  `MemFs`, `Stdio.Capture`, `Env.Fixed` and `Clock.Test`, asserting stdout, stderr and the exit
  code. Pure helpers (`dirname_of`, `basename_of`, `wc_feed`, `head_cut`, `tail_start`,
  `compare_at`, `color_enabled`) are tested directly.
- **Shell integration tests** (`tests/integration.sh`, 202 assertions) run the compiled binary
  against a temporary directory to cover what only a real process shows: arguments, exit statuses,
  colours on a pipe, permission errors, symlinks, and the wall time of `bsleep`.
- **Conformance tests** (`tests/conformance.sh`, 93 comparisons) run the same fixtures through GNU
  coreutils as described above.

## Pure Blood and what would need FFI

Pure Blood covers: argument parsing, listing, reading, writing, creating, removing, copying,
renaming, path arithmetic, environment, sleep and time formatting — all through `std.sys`.

What would need a foreign binding, now or later: owner/group, access time, block counts and block
size (`statx(2)` fields missing from `std.sys.Stat`); `uname(2)`; fifo/socket classification
(`FileKind` collapses both into `Other`); creating symlinks, hard links and special files
(`symlink(2)`, `link(2)`, `mkfifo(2)`); and anything ioctl- or netlink-shaped such as reading kernel
module or network state, which is out of scope for this toolbox. Each of those is listed with its
unblocking condition in [SYSCALLS.md](SYSCALLS.md).
