# Gap analysis

What Blood 0.0.26 does not provide for these tools yet, what `blood-linux` does instead, and what a later version could do. Every item marked **BLOCKED** is a real limit of the standard library or the package format, not a missing feature of the tools.

## BLOCKED — standalone binaries per tool

A Blood package has one entry point (`entry: "blinux.main"`), so `bls`, `bcat` and the rest are subcommands of one `blood-linux` binary rather than nine separate executables.

*Design note:* the binary already receives `argv[0]` through `std.os.args()`. A future version can dispatch on the program name when it ends in `bls`, `bcat`, … so symlinks named after the tools work without a second build. That needs a decision about naming a binary whose name collides with the subcommand, so it is left for after v0.1.0.

## BLOCKED — `buname` does not call `uname(2)`

The standard library exposes no `uname` service. `buname` reads the same strings from `/proc/sys/kernel/ostype`, `hostname`, `osrelease` and `version`, and names the machine from `std.os.host_cpu()` (the CPU the binary runs on: `x86_64` or `aarch64`).

Consequences:

- Without `/proc` (a chroot, an unusual container), `-r` and `-v` print `unknown` and `-s` falls back to `Linux`.
- `-a` stands for every field the tool knows; there is no separate OS name field (`-o`).
- The machine string reflects the build target, which is the same thing `uname -m` reports for a normal build.

*Design note:* a real `uname(2)` call would need a `std.sys` binding for the syscall. Until then `/proc` is the closest honest equivalent; the tool never reports a value it did not read.

## BLOCKED — `bstat` reports only what `std.sys.Stat` exposes

`std.sys.Stat` carries the file kind, length, mode word and modification time. There is no inode number, link count, owner or group, access or change time, or nanosecond precision in the type, so `bstat` prints `file`, `kind`, `size`, `mode` (octal plus the `-rw-r--r--` form) and `mtime` only.

*Design note:* the fields would slot into the existing `key: value` output without changing the exit codes. Add them when `std.sys.Stat` carries them, so the tool stays free of foreign calls.

## BLOCKED — `bls` extras

`bls` lists a directory sorted byte by byte, with `-l` (mode, size, mtime) and `-a` (dot files). It does not implement:

- symlink targets in `-l`, recursion (`-R`), size units other than the fixed `-l` format, colour output, or sort keys (`-t`, `-S`, `-r`);
- reading of directory entries directly; names come from `std.sys.Fs.list`, which already supplies `name`, `kind` and `hidden`.

*Design note:* every one of these is a small addition on top of the current line formatter. Colour is deliberately left out so piped output stays plain.

## BLOCKED — `benv` cannot change the environment

`std.sys.Env` is a read-only snapshot service; there is no way to add or remove a variable for a child process. `benv` therefore prints `NAME=VALUE` lines, sorted, filtered by the names given as arguments. A `-i` or `NAME=VALUE` setter would need both a mutable environment service and a process-spawn service.

## BLOCKED — `bsleep` is whole seconds only

`std.time.sleep` takes a `std.time.Duration`, but no duration parser is exposed, and `std.sys.Clock` does not report whether the sleep was interrupted. `bsleep` therefore accepts a non-negative whole number of seconds and exits 2 on anything else.

*Design note:* suffixes (`500ms`, `1m`) and fractional seconds can be parsed in pure Blood on top of the existing `Duration`; the tool's argument parsing already has a dedicated function for it.

## BLOCKED — no standard input

`bcat` reads named files only; `-` does not mean standard input. The `std.sys.Stdio` service does expose the input stream, but the tools in v0.1.0 are all file- and argument-driven, so the extra path is left for later.

## Not blocked, deliberately out of scope

- **Locale-aware sorting** — listings sort by bytes so output is identical on every machine and in every test.
- **Kernel features** — `blood-linux` is a userspace toolbox. It does not load modules, create namespaces, or claim any kernel support.

## Verification gaps on the development machine

The Blood 0.0.26 toolchain on Windows needs the MSVC C runtime link libraries to produce executables. On a machine without Visual Studio Build Tools, `blood check` and `blood lint` run, but `blood test` and `blood build` cannot link. The repository's CI runs the full sequence (type check, lint, VM tests, native Linux build, shell integration tests) on `ubuntu-latest`, and that is where the release binary is built.
