# Importable helper libraries

Every tool in `blood-linux` is built from pure helpers that know nothing about a command line: they
take strings, numbers and `std.sys.Stat` values and give back strings, numbers and lists. Those
helpers live in ordinary Blood modules inside the `blinux` namespace, are covered by the same
`blood test` suite as the tools, and another Blood project can depend on them without taking any
of the CLI code.

The package stays pure Blood 0.0.30 with `caps: [.Fs, .Env, .Stdio, .Clock]`: a helper that touches
the file system declares `needs { std.sys.Fs }` (and one that only reformats text needs nothing at
all), so a caller sees exactly which capability a helper requires.

```sh
blood add saboorsarem/blood-linux
```

```blood
import blinux.paths
import blinux.args
import blinux.fmt
```

## `blinux.paths` — path strings without I/O

| Function | Result |
| --- | --- |
| `dirname_of(path)` | the directory part: `a/b` → `a`, `name` → `.`, `/a` → `/` |
| `basename_of(path)` | the last component, trailing slashes ignored |

## `blinux.args` — flag and operand parsing

| Function | Result |
| --- | --- |
| `join_path(dir, name)` | `dir/name`, without doubling a trailing slash |
| `parent_path(path)` | the parent of a path, the way `dirname_of` computes it |
| `name_before(a, b)` | true when `a` sorts before `b` byte by byte |
| `sort_names(names)` | a new list sorted by `name_before` |
| `is_hidden_name(name)` | true for a name that starts with `.` |
| `parse_duration_ns(text)` | nanoseconds for `2`, `0.25`, `500ms`, `2m`, `1h`, `1d` |
| `unit_factor_ns(suffix)` | the nanosecond factor of one unit suffix |
| `parse_count(text)`, `parse_count_spec(text)` | a non-negative count, and a signed one (`+N`, `-N`) with its `CountSign` |
| `parse_echo_args`, `parse_wc_args`, `parse_lines_args`, `parse_ls_args`, `parse_move_args`, `parse_mkdir_args`, `parse_rm_args` | the parsed flag structures of the matching tools, reusable by a caller that wants the same CLI rules |
| `parse_sort_key`, `parse_color_mode` | `SortKey` and `std.sys.ColorMode` from their word forms |
| `operands(args)` | the arguments that are not flags |

The parsed structures are plain data: `LsArgs`, `WcArgs`, `LinesArgs`, `MoveArgs`, `EchoArgs`,
`MkdirArgs`, `RmArgs`, `CountSpec`, `CountSign`, `SortKey`.

## `blinux.fmt` — formatting

| Function | Result |
| --- | --- |
| `format_size(bytes)` | the shortest unit that fits (`1.5 KiB`) |
| `mode_string(mode)` | the nine permission letters plus setuid/setgid/sticky |
| `pad_left(text, width)`, `pad_right(text, width)` | space padding to a column width |
| `kind_letter(kind)` | `d` for a directory, `l` for a link, `-` otherwise |

## `blinux.io` — the shared stream helpers

| Function | Needs | Result |
| --- | --- | --- |
| `out(text)`, `err(text)` | `std.sys.Stdio` | one write on standard output, or standard error |
| `write_bytes(bytes)` | `std.sys.Stdio` | raw bytes on standard output |
| `read_stdin_all()` | `std.sys.Stdio` | the whole of standard input as `Bytes` |
| `read_line_stdin()` | `std.sys.Stdio` | one line, or `None` at end of input |
| `trim_last(text)` | — | the text without its last byte |

## `blinux.texttools` — text shaping

| Function | Needs | Result |
| --- | --- | --- |
| `text_lines(text)` | — | the lines of a text: the final newline does not add an empty line, and a `\r\n` ending is trimmed |
| `lexical_absolute(path)` | `std.sys.Env` | an absolute path with `.` and `..` folded out, without asking the kernel |

`cmd_seq`, `cmd_nl`, `cmd_tee`, `cmd_tr`, `cmd_uniq`, `cmd_cut` and `cmd_realpath` live in the same
module and answer a `u8` exit code, so a project that wants one of those tools can call it directly.

## `blinux.filetools` — ordering, globbing and walking

| Function | Needs | Result |
| --- | --- | --- |
| `numeric_prefix(line)` | — | the leading integer of a line, or zero |
| `line_before(a, b, numeric)` | — | true when `a` sorts before `b`, numerically or by bytes |
| `sort_lines(lines, numeric)` | — | a newly sorted list of lines |
| `glob_match(pattern, text)` | — | shell-style match with `*` and `?` |
| `parse_find_args(args)`, `find_matches(args, name, kind)` | — | the `bfind` tests as data, and one entry tested against them |

## `blinux.wc` and `blinux.head` — chunked counting and slicing

| Function | Result |
| --- | --- |
| `wc_feed(mut count, chunk)`, `wc_line`, `wc_space` | streaming word and line counting into a `WcCount` |
| `head_stop`, `head_span`, `trim_tail` | where `bhead` stops inside a chunk and which bytes it keeps |
| `posix_skip_lines`, `drop_cut`, `keep_from`, `tail_start`, `count_delims` | the signed-count arithmetic shared by `bhead` and `btail` |
| `source_paths`, `source_label` | the operands to read and the `==> name <==` label for one |

## What a library here is not

- No globals, no hidden I/O: every helper that reads or writes declares the capability it needs.
- No CLI text: the `cmd_*` entry points are the only functions that print usage or set an exit code;
  everything else returns a value.
- No `std.os` bindings and no FFI: the modules use only `std.sys`, `std.text`, `std.num` and
  `std.bytes`, so they run against Blood's in-memory layers in tests.

`bloodOS` and `blood-stars` can take `paths`, `args`, `fmt` and `io` as they are; the remaining
modules are imported per job.
