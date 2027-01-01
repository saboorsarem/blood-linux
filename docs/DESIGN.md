# Design

`blood-linux` is a small userspace toolbox written in pure Blood 0.0.30: one package, one binary,
twenty-nine subcommands, no foreign code. This document explains the model the code follows. The module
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

## Invoking a tool by its own name

A link named after a tool runs that tool directly: with `ln -s blood-linux bls`, the command
`./bls -l /etc` is `blood-linux bls -l /etc`, and `./bls --help` prints `bls`'s own usage. The
program name comes from `std.os.argv0_bytes()`, which hands back the exact word the kernel
received, so the link name survives the invocation; `basename_of` reduces it to its last
component and `tool_from_program` answers the tool name or the empty string. When the name is not
a tool (`blood-linux` itself, or any other name), the first argument selects the tool as before.
The test layers provide no argument table, so the decision is unit-tested through
`tool_from_program` and `run_program`, and the link behaviour is asserted in the shell integration
tests.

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
an unparseable duration — prints the one-line usage and returns 2 instead. A prompt is the same
shape without the trailing newline: `bmv: overwrite 'notes.txt'? `, answered on standard input
with `y`/`Y` for yes; anything else, including a closed input, is no.

Every path-taking tool accepts `--`: the word ends the flags, so a name that starts with `-` can be
passed as an operand (`bstat -- ./-odd.txt`, `bcp -- -a.txt b.txt`). `operands` in `src/args.blood`
is the shared helper for the tools that take paths and no flags.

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
- `bhead` streams and stops: each chunk is examined by `head_span` (how many bytes to write, how
  many lines that used, whether the limit fell inside the chunk) and the read loop ends as soon as
  the `N`th line or the `N`th byte is written. An endless producer is cut off at the limit rather
  than read to end of input.
- `btail` streams through a bounded buffer: after each chunk `trim_tail` drops everything before
  the last `N` lines (`tail_start`) or the last `N` bytes, so memory is the size of the retained
  tail, not of the file.
- `-c N` on both tools is a byte count instead of a line count (`-c N`, `-cN`, `--bytes=N`).
- `bhead -n -N` (all but the last `N` lines, `-c -N` for bytes) keeps a lag buffer of the last `N`
  lines and writes everything older: memory stays at the size of the withheld tail.
- `btail -n +N` (from line `N`, `-c +N` from byte `N`, both one-based) streams: it drops the first
  `N - 1` lines (or bytes) with `head_stop` and copies the rest untouched.
- Several operands get GNU's `==> name <==` header, separated by a blank line, and only for the
  sources that opened — a missing file prints its error and no header. One operand prints no
  header at all, and `-` is labelled `standard input`. `-q` turns headers off whatever the operand
  count, `-v` turns them on for a single file too.
- `-z` makes the line delimiter NUL instead of newline: every counting and slicing helper takes the
  delimiter as a parameter (`head_stop`, `head_span`, `tail_start`, `trim_tail`, `drop_cut`,
  `count_delims`), so `-z -n 2`, `-z -n -1` and `-z -n +2` work like their newline forms.
- `brm -v` prints `removed 'path'` for each path that went; `bcp -v` prints
  `copied 'from' -> 'to'` per file; `bmv -v` prints `renamed 'from' -> 'to'`.
- Inside a `bcp -r` walk, `-n` skips an existing file quietly (as `cp -n` does) while `-i` asks per
  file with `bcp: overwrite 'path'? `; the "not replacing" refusal is kept for the destination
  named on the command line.
- `bls -l` stats each entry once, and only the fields `std.sys.Stat` carries.
- Measured on a 30 MB, 4-million-line file: `bhead -n 1` peaks at about 2 MB of resident memory
  where the earlier read-it-all version peaked at about 62 MB, and `btail -n 1` stays at about
  2 MB too. The output of both matches GNU `head`/`tail` byte for byte on the same file.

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
| a path that cannot be read or stat'ed | exit `1` | `ls` exits `2` for an unreadable directory, `1` for a missing file | one code for "the operand failed", whichever operand did |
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
| `bmv -n` on an existing destination | exit 1 with `bmv: not replacing '…'` | older coreutils exited 0 silently, newer ones exit 1 with a message | the move did not happen, so the exit code says so; the conformance run compares the outcome, not the status, because coreutils versions differ |
| `bsort` order | byte order, always | locale collation | the same output on every machine; `LC_ALL=C sort` is the reference |
| `bsort -n` | compares the leading integer, ties break by bytes | compares the whole number, ignoring blanks and thousands separators | one comparison rule that needs no locale |
| `bfind` order | the order `Fs.list` returns, depth first | directory order of `find(1)` | the conformance run sorts both outputs before comparing |
| `bfind` links | listed, never followed | `find -L`/`-H` can follow | the same no-follow policy as `bls -R` |
| `bseq`/`bnl`/`btr`/`buniq`/`bcut` | the same bytes as coreutils on the supported flags | — | the conformance run compares all of them directly |

Everything else — `bcat`, the numbers `bwc` counts, `bhead`/`btail` byte-for-byte, the short forms
`bls`, `bls -a`, `bls -F`, `bls -d`, `becho`, `bdirname`, `bbasename`, `bseq`, `bnl`, `btee`, `btr`,
`buniq`, `bcut`, `bsort`, `bfind`, `brealpath`, and the success/failure status of `bmkdir`,
`brmdir`, `btouch`, `brm`, `bcp`, `bmv` — matches GNU coreutils with `LC_ALL=C`.

## Testing strategy

- **Blood unit tests** (`src/*_tests.blood`, 109 tests) run the `cmd_*` functions against
  `MemFs`, `Stdio.Capture`, `Env.Fixed` and `Clock.Test`, asserting stdout, stderr and the exit
  code. Pure helpers (`dirname_of`, `basename_of`, `wc_feed`, `head_cut`, `tail_start`,
  `compare_at`, `color_enabled`) are tested directly.
- **Shell integration tests** (`tests/integration.sh`, 339 assertions) run the compiled binary
  against a temporary directory to cover what only a real process shows: arguments, exit statuses,
  colours on a pipe, permission errors, symlinks, and the wall time of `bsleep`.
- **Conformance tests** (`tests/conformance.sh`, 191 comparisons) run the same fixtures through GNU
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
