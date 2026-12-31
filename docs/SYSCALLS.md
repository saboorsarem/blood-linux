# Syscall and API coverage

Which Linux interfaces each tool stands on, what Blood 0.0.28 exposes for them, and what is
missing. The standard library wraps the kernel in `std.sys`; this package calls that wrapper and
never declares a syscall of its own, because it takes no `.Ffi` capability.

Legend:

- **std** — reachable through a `std.sys` / `std.os` / `std.time` function today.
- **BLOCKED** — the kernel offers it, Blood 0.0.28 does not expose it safely, so the tool either
  reports less or refuses (see [BUGS.md](BUGS.md) and [GAP_ANALYSIS.md](../GAP_ANALYSIS.md)).
- **out of scope** — deliberately not part of a userspace toolbox.

## File system

| Linux call | Kernel interface | Blood surface used | Status |
| --- | --- | --- | --- |
| stat, lstat | `statx(2)`, `newfstatat(2)` | `std.sys.Fs.lstat`, `Fs.stat` → `std.sys.Stat` | std |
| fstat | `fstat(2)` | `std.sys.Fs.stat_fd` | std |
| open | `openat(2)` | `std.sys.Fs.open` with `std.sys.OpenHow` (`Read`, `WriteOnly`, `ReadWriteCreate`, `Exists`, …) | std |
| read / write | `read(2)`, `write(2)` | `Fs.read_some`, `Fs.write_all`, `Fs.read_at` | std |
| close | `close(2)` | `Fs.close` | std |
| read a whole file | `read(2)` loop | `Fs.read`, `Fs.read_text`, `Fs.write_text` | std |
| read a directory | `openat(2)` + `getdents64(2)` | `std.sys.Fs.list` → `std.sys.DirEntry` | std |
| mkdir one | `mkdirat(2)` | `Fs.create_dir_mode(path, 0o755)` | std |
| mkdir -p | `mkdirat(2)` loop | `Fs.make_dir_all` | std |
| rmdir | `unlinkat(AT_REMOVEDIR)` | `Fs.remove` (refuses a non-empty directory) | std |
| unlink | `unlinkat(2)` | `Fs.remove` | std |
| rm -r | `unlinkat(2)` walk | `Fs.remove_tree` | std |
| rename | `renameat2(2)` | `Fs.rename` | std |
| copy a file | `openat`/`read`/`write` or `copy_file_range` | `Fs.copy_file_with(from, to, CopyOptions)` | std |
| set times | `utimensat(2)` | `Fs.set_times(path, .Now, .Now)` | std |
| read a link target | `readlinkat(2)` | `Fs.read_link` | std |
| resolve a path | `realpath(3)` / `readlinkat` walk | `Fs.resolve` | std |
| exists | `statx(2)` | `Fs.exists` | std |
| create a symlink or hard link | `symlinkat(2)`, `linkat(2)` | — | **BLOCKED**: no `Fs` function; `bcp` of a link is refused |
| create a fifo or device node | `mknodat(2)`, `mkfifo(3)` | — | out of scope |
| change owner | `fchownat(2)` | — | **BLOCKED**: no `Fs` function |
| change permission bits | `fchmodat(2)` | — | **BLOCKED**: no `Fs` function (`chmod` cannot be a tool; `create_dir_mode` and `CopyMode` only set bits at creation) |
| truncate | `truncate(2)` | `Fs.open` with `WriteOnly` truncates | std |
| file locking | `flock(2)` | `Fs.lock` | std, unused by these tools |
| hard-link/device identity | `statx(2)` | `std.sys.Stat.file_id` | std |
| flush to disk | `fsync(2)`, `fdatasync(2)` | `Fs.sync`, `Fs.write_atomic` | std, unused (tools write small files) |

## Metadata fields

`std.sys.Stat` carries `kind`, `len`, `mode`, `inode`, `inode_hi`, `dev`, `nlink`, `modified`,
`changed`. The kernel returns more, and these tools cannot show it:

| Field | `ls`/`stat` use | Blood surface | Status |
| --- | --- | --- | --- |
| size | `bls -l`, `bstat` | `Stat.len` | std |
| mode bits | `bls -l`, `bstat` | `Stat.mode` | std |
| inode | `bls -i`, `bstat` | `Stat.inode` | std |
| link count | `ls -l` column | `Stat.nlink` | std (read, not printed by `bls -l`) |
| mtime | `bls -l`, `bls -t`, `bstat` | `Stat.modified` | std |
| ctime | `bstat` | `Stat.changed` | std |
| device | `bstat` | `Stat.dev` | std |
| kind | `bls -l` letter, `-F` mark | `Stat.kind` (`File`, `Dir`, `Symlink`, `Other`) | std, but coarse |
| **uid / gid** | `ls -l`, `-o`, `-g`, `bstat` | — | **BLOCKED** |
| **atime** | `ls -lu`, `bstat` | — | **BLOCKED** |
| **blocks (512 B), block size** | `ls -s`, `du`, `stat` | — | **BLOCKED** |
| **file type of a fifo / socket / device** | `ls -F` marks `|`, `=`, `b`, `c` | `FileKind` answers `Other` | **BLOCKED** |
| birth time | `stat --time=birth` | — | **BLOCKED** |

## Process, environment and terminal

| Linux call | Kernel interface | Blood surface used | Status |
| --- | --- | --- | --- |
| arguments after the program name | startup vector, `/proc/self/cmdline` | `std.os.args()` | std |
| the program's own name (`argv[0]`) | startup vector | `std.os.argv0_bytes()` | std — used to dispatch by link name (see DESIGN.md) |
| environment | `environ` | `std.os.environ_bytes()` | std |
| getenv | runtime | `std.sys.Env` (`variable`, `hostname`) | std |
| terminal test | `isatty(3)` | `std.sys.Stdio.is_tty(1)` | std |
| write to stdout / stderr | `write(2)` | `std.sys.Stdio` through `out` / `err` | std |
| read from stdin | `read(2)` | `std.sys.Stdio.read_in`, `read_line_stdin` | std |
| exit status | `exit_group(2)` | `main() -> u8` | std |
| sleep | `clock_nanosleep(2)` | `std.sys.Clock.sleep` with `std.time.nanos` | std |
| monotonic / wall time | `clock_gettime(2)` | `std.sys.Clock` | std |
| host name | `uname(2)` (`nodename`) or `gethostname(2)` | `std.sys.Env.hostname()` | std |
| **uname(2)** fields `sysname`, `release`, `version`, `machine` | `uname(2)` | `std.os.UnameSys` — an `extern service`, needs `.Ffi` | **BLOCKED**: `buname` reads `/proc/sys/kernel/*` instead |
| the running executable's real path | `/proc/self/exe` | `std.sys.Process.self_path` | std, unused: it resolves links, so the link name comes from `argv[0]` instead |
| signals (SIGPIPE handling, EINTR reporting) | `sigaction(2)`, `write(2)` return | default disposition only | **BLOCKED**: `std.sys.Clock.sleep` does not report an interrupted sleep; `bsleep` cannot tell a completed sleep from an interrupted one |
| setting process limits, priority | `setpriority(2)`, `setrlimit(2)` | — | out of scope |
| spawn a child (`nice`, `xargs`) | `fork(2)`/`clone(2)`, `execve(2)` | `std.sys.Process` (spawn) | std, out of scope for v0.1.0 |

## Text tools and the walks they use

The nine tools added in the phase-1 pass stand on the same `std.sys.Fs` and `std.sys.Stdio`
surface as the rest; none of them needs a call the twenty do not already make.

| Tool | Calls |
| --- | --- |
| `bseq`, `bnl`, `buniq`, `bcut`, `btr`, `bsort` | `Fs.read_text` for a file operand, `Stdio.read_in` for standard input, `Stdio.write_out` for the result — the sorting, cutting, numbering and translating are pure `str` and `[u8]` work |
| `btee` | `Stdio.read_in` once for the whole input, then `Stdio.write_out` and `std.sys.write_text` per file; `-a` reads the existing file with `Fs.read_text` and writes the concatenation back, so a large stream is held in memory |
| `brealpath` | `Fs.resolve` (`realpath`); when the kernel cannot fold a path whose middle components are missing, the tool folds `.` and `..` itself and reads `PWD` from `Env` for a relative operand |
| `bfind` | `Fs.list` per directory and `Fs.lstat` per entry through `std.sys.Stat`; symlinks are listed and never descended into, so no cycle needs `Stat.file_id` here |
| `bcp` / `bmv` | `Fs.copy_file_with`, `Fs.make_dir_all`, `Fs.set_times(path, .At(t), .At(t))` for the mtime, `Fs.rename`, `Fs.remove` and `Fs.remove_tree` for the cross-filesystem fallback |

## What would unblock each BLOCKED row

| Item | Unblocking condition |
| --- | --- |
| `ls -l` ownership columns, `-o`, `-g`, `bstat` uid/gid | `uid` and `gid` added to `std.sys.Stat` (the kernel's `statx` already returns them) |
| `ls -s`, `stat` block counts | `blocks` and `block_size` on `std.sys.Stat` |
| `ls -lu`, `bstat` atime | `accessed` on `std.sys.Stat` |
| `-F` marks for fifo/socket, `bls -l` kind letter for them | `Fifo`, `Socket`, `CharDev`, `BlockDev` variants on `std.sys.FileKind` |
| `buname` calling `uname(2)` directly | a safe `std` wrapper for `uname(2)` (the way `Env.hostname()` already wraps it) or a decision to take `.Ffi` for that one binding |
| `bsleep` reporting an interrupted sleep | a sleep that returns the remaining time or an `EINTR` indication |
| symlink creation, `chmod`, `chown` tools | `symlink_at`, `chmod_at`, `chown_at` on `std.sys.Fs` |
| one binary per tool name | a package format with more than one entry point (see ROADMAP) |

## What this package never calls

No raw syscall declarations (`extern fn` / `extern service`), no `std.os` unix-call escape hatch,
no ioctl, no netlink, no `/proc` reading beyond `buname`'s four kernel files
(`/proc/sys/kernel/ostype`, `hostname`, `osrelease`, `version`), no socket or network API. Those
belong to other kinds of program, and Blood would need capabilities this package does not ask for.
