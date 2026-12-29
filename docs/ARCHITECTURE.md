# Architecture

`blood-linux` is a single Blood package (`package.blood`) with one entry point, `blinux.main`, that dispatches on the first argument. Every tool is a plain function over the argument list and the standard library's services; nothing reaches outside `std.sys`, `std.os` and `std.time`.

## Module layout

| Module | Role |
| --- | --- |
| `src/main.blood` | `main`, `run`, `dispatch`, the usage text, the `--version` / `--help` paths and the exit codes |
| `src/args.blood` | argument parsing for `bls` and `becho`, word joining, duration parsing, name order and hidden-name tests |
| `src/fmt.blood` | human-readable sizes, POSIX mode strings, padding and the kind letter used by `bls -l` |
| `src/io.blood` | the two output helpers (`out`, `err`) every tool writes through |
| `src/ls.blood` | `bls`: directory listing and the `-l` line format |
| `src/cat.blood` | `bcat`: file contents over `std.sys.Fs.read` |
| `src/echo.blood` | `becho`: words joined with single spaces |
| `src/stat.blood` | `bstat`: kind, size, octal mode, mode string and mtime |
| `src/env.blood` | `benv`: `std.os.environ_bytes()` split into `NAME=VALUE` lines, sorted and optionally filtered |
| `src/uname.blood` | `buname`: reads `/proc/sys/kernel/{ostype,hostname,osrelease,version}` and names the machine from `std.os.host_cpu()` |
| `src/sleep.blood` | `bsleep`, `btrue`, `bfalse` |
| `src/*_tests.blood` | VM tests for the modules above |

## Capabilities

The root provides the machine layer once:

```blood
provide { std.sys.Host } {
    let args = std.os.args()
    run(args)
}
```

`std.sys.Host` is the standard library's bundle of the machine layers: file system, environment, standard streams and clock. Each tool declares exactly the services it uses — `cmd_ls` needs `std.sys.Fs` and `std.sys.Stdio`, `cmd_sleep` needs `std.sys.Stdio` and `std.sys.Clock`, `cmd_env` needs `std.sys.Env` and `std.sys.Stdio` — and the type checker refuses any call that asks for a service the enclosing function does not hold. That is also what lets the tests swap in `std.sys.MemFs`, `std.sys.Env.Fixed`, `std.sys.Stdio.Capture` and `std.sys.Clock.Test` without touching the tool code.

## Exit codes

`0` on success, `1` when a named file or directory cannot be read or stat'ed (`bcat`, `bls`, `bstat`) or for `bfalse`, and `2` for a usage error (missing operand, a duration `bsleep` cannot parse, an unknown subcommand).

## Text output

- `bls` sorts names byte by byte with `sort_names`, so listings are stable across locales.
- `bls -l` prints the kind letter and mode from `mode_string`, the size from `format_size`, and the mtime from `std.time.format_rfc3339`.
- `bstat` prints one `key: value` line per field so the output is easy to read and to assert on.
- `benv` sorts its lines so `benv` output is diffable; pass names to narrow it to those variables.
- Errors go to standard error and name the tool that failed, as `bcat: /missing: cannot read`.

## Testing strategy

Tools are pure functions of `(args, services)`. The VM tests provide in-memory layers and assert on captured stdout, stderr and the returned exit code, so they are deterministic and need no files on disk. The shell integration tests in `tests/integration.sh` then run the compiled binary against a temporary directory to check what only a real process can show: argv handling, exit statuses, and output written to the actual standard streams.
