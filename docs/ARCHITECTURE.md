# Architecture

`blood-linux` is a single Blood package (`package.blood`) with one entry point, `blinux.main`, that dispatches on the first argument. Every tool is a plain function over the argument list and the standard library's services; nothing reaches outside `std.sys`, `std.os` and `std.time`.

## Module layout

| Module | Role |
| --- | --- |
| `src/main.blood` | `main`, `program_name` (`argv[0]`), `tool_from_program`, `run_program`, `run`, `dispatch`, the tool list, the usage text, per-tool `--help` and the exit codes |
| `src/args.blood` | argument parsing for every tool (`bls` with the colour policy, `becho`, `bwc`, `bhead`/`btail` with signed counts, `bmkdir`, `brm`, `bcp`/`bmv` with `-i`/`-n`, `bfind`), the `operands` helper that honours `--`, path joining and parent paths, word joining, duration parsing, name order and hidden-name tests |
| `src/fmt.blood` | human-readable sizes, POSIX mode strings, padding and the kind letter used by `bls -l` |
| `src/io.blood` | the output helpers (`out`, `err`, `write_bytes`) every tool writes through, and the standard-input readers (`read_stdin_all`, `read_line_stdin`) |
| `src/ls.blood` | `bls`: directory listing, sorting, recursion, colour, `-d`/`-F`, and the `-l` line format |
| `src/cat.blood` | `bcat`: file contents over `std.sys.Fs.open` + `read_some`, and standard input over `std.sys.Stdio.read_in` |
| `src/echo.blood` | `becho`: words joined with single spaces |
| `src/stat.blood` | `bstat`: the `key: value` lines, kind names and octal modes |
| `src/wc.blood` | `bwc`: chunked line, word and byte counting |
| `src/head.blood` | `bhead` / `btail`: streaming line and byte slicing with a delimiter parameter (`head_span`, `head_stop`, `trim_tail`, `drop_cut`, `keep_from`, `tail_start`, `count_delims`), signed counts, multiple files, `-q`/`-v` headers and `-z` NUL records |
| `src/fsops.blood` | `bmkdir`, `brmdir`, `btouch`, `brm`: create, remove and touch paths |
| `src/moveops.blood` | `bcp`, `bmv`: rename with a copy-and-remove fallback across filesystems, file copy through `copy_file_with` with the source mtime stamped back, a recursive tree copy guarded against copying a directory into itself |
| `src/paths.blood` | `bdirname`, `bbasename` and the pure `dirname_of`/`basename_of` helpers |
| `src/texttools.blood` | `bseq`, `bnl`, `btee`, `btr`, `buniq`, `bcut`, `brealpath`, and the pure `text_lines` and `lexical_absolute` helpers |
| `src/filetools.blood` | `bsort`, `bfind`, and the pure `numeric_prefix`, `line_before`, `sort_lines`, `glob_match`, `parse_find_args` and `find_matches` helpers |
| `src/env.blood` | `benv`: `std.os.environ_bytes()` split into `NAME=VALUE` lines, sorted and optionally filtered |
| `src/uname.blood` | `buname`: host name from `std.sys.Env.hostname()`, the other kernel fields from `/proc/sys/kernel/*`, machine from `std.os.host_cpu()` |
| `src/sleep.blood` | `bsleep`, `btrue`, `bfalse` |
| `src/*_tests.blood` | tests for the modules above |
| `tests/integration.sh` | shell assertions against the built binary (arguments, exit codes, colours, symlinks, streams) |
| `tests/conformance.sh` | differential checks against GNU coreutils on the same fixtures |

The documents around this one: [DESIGN.md](DESIGN.md) (the model), [LIBRARIES.md](LIBRARIES.md)
(the importable helper surface), [SYSCALLS.md](SYSCALLS.md) (coverage), [BUGS.md](BUGS.md) (known
limits), [ROADMAP.md](ROADMAP.md) (the plan) and [GAP_ANALYSIS.md](../GAP_ANALYSIS.md) (what Blood
0.0.30 blocks and why).

## Capabilities

The root provides the machine layer once:

```blood
provide { std.sys.Host } {
    let args = std.os.args()
    run(args)
}
```

`std.sys.Host` is the standard library's bundle of the machine layers: file system, environment, standard streams and clock. Each tool declares exactly the services it uses — `cmd_ls` needs `std.sys.Fs`, `std.sys.Env` and `std.sys.Stdio`, `cmd_sleep` needs `std.sys.Stdio` and `std.sys.Clock`, `cmd_env` needs `std.sys.Env` and `std.sys.Stdio` — and the type checker refuses any call that asks for a service the enclosing function does not hold. That is also what lets the tests swap in `std.sys.MemFs`, `std.sys.Env.Fixed`, `std.sys.Stdio.Capture` and `std.sys.Clock.Test` without touching the tool code.

The package declares no `.Ffi` capability, so it cannot declare or provide an `extern service`; that is why `buname` reads `/proc` instead of calling `uname(2)` (see `GAP_ANALYSIS.md`).

## Listing model (`bls`)

`parse_ls_args` produces an `LsArgs` value: `long`, `all`, `human`, `recursive`, the requested `color` policy, the resolved `paint` flag and the paths. `cmd_ls` resolves `paint` once (via `color_enabled`) and calls `visit_path` for each operand:

- a file operand is printed as one formatted line;
- a directory is listed with `list_dir`, which sorts names, prints one line per entry, and — with `-R` — collects subdirectories and visits each one after the parent, preceded by a blank line and a `path:` header.

`format_line(name, stat, opts)` is the single place the long form is built: kind letter, mode string, size (raw bytes, or `format_size` with `-h`), RFC 3339 mtime and the name, painted when `opts.paint` is set. `paint_name` and `ansi_code` map kinds to colours and are pure, so the colour tests need no terminal.

## Exit codes

`0` on success, `1` when a named file or directory cannot be read, stat'ed, created, copied or removed (`bcat`, `bls`, `bstat`, `bcp`, `bmv`, `brm`), when `benv` finds none of the names it was given, when a stream fails, or for `bfalse`, and `2` for a usage error (missing operand, an unknown flag, a duration `bsleep` cannot parse, an unknown subcommand). The full table is in [DESIGN.md](DESIGN.md#error-model).

## Text output

- `bls` sorts names byte by byte with `sort_names`, so listings are stable across locales.
- `bls -l` prints the kind letter and mode from `mode_string`, the size from `format_size` or the raw byte count, and the mtime from `std.time.format_rfc3339`.
- `bstat` prints one `key: value` line per field so the output is easy to read and to assert on.
- `benv` sorts its lines so its output is diffable; pass names to narrow it to those variables.
- Errors go to standard error and name the tool that failed, as `bcat: /missing: cannot read`.
- Colour is opt-in: `--color` paints unconditionally, `--color=auto` only on a terminal with `NO_COLOR` unset, and anything else stays plain, so piped output never carries escapes.

## Testing strategy

Tools are pure functions of `(args, services)`. The Blood tests provide in-memory layers and assert on captured stdout, stderr, stdin and the returned exit code, so they are deterministic and need no files on disk. The shell integration tests in `tests/integration.sh` then run the compiled binary against a temporary directory to check what only a real process can show: argv handling, exit statuses, colours on a pipe, permission-denied paths, symlinks and the elapsed time of a fractional `bsleep`. The conformance tests in `tests/conformance.sh` go one step further and require the same output as the GNU tool for the same input; the differences that are intentional are listed in [DESIGN.md](DESIGN.md#conformance-with-coreutils).
