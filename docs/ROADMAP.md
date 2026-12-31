# Roadmap

`blood-linux` stays pure Blood 0.0.28, MIT-licensed, without foreign code, AI features or kernel
pretensions. The plan is ordered by what Blood lets the code do today: each phase is shippable on
its own, and later phases wait on standard-library support rather than on guesswork.

Version policy for now: everything below lands under `0.1.0` on `main` with the release assets
rebuilt in place; a 0.2.0 comes only when a phase ships a new public promise (a library or a new
tool family) and the owner chooses to name it.

## Phase 0 — harden the twenty tools (shipped)

Shipped in v0.1.0:

- 20 tools: `bls bcat becho bstat bwc bhead btail benv buname bmkdir brmdir btouch brm bcp bmv
  bdirname bbasename bsleep btrue bfalse`, each with `--help`, the shared `tool: reason 'path'`
  errors and 0/1/2 exit codes.
- No-follow symlink policy, streaming `bcat`, chunked `bwc`, loop-safe `-R`, `bsleep` units,
  colour precedence, recursive copy guarded against copying a directory into itself.
- Streaming `bhead`/`btail` with a `-c N` byte mode: `bhead` stops reading at its limit (an endless
  producer is cut off), `btail` holds only the retained tail, and a 30 MB input peaks at about 2 MB
  of memory instead of 62 MB.
- `argv[0]` dispatch: a link named after a tool runs that tool with its own arguments.
- `bhead`/`btail` with several operands (`==> name <==` headers, a blank line between files, no
  header for a file that could not be opened) and signed counts: `-n -N` all but the last `N`
  lines (`-c -N` bytes), `-n +N` from line `N` (`-c +N` bytes).
- `bmv`/`bcp` with `-i` (ask before replacing) and `-n` (never replace) — checked per file inside a
  `bcp -r` walk too — `-v` on `brm`, `bcp` and `bmv`, and `--` to end flags in every path-taking
  tool.
- `bhead`/`btail -q` (never a header), `-v` (always one) and `-z` (NUL-terminated records).
- CI on `ubuntu-latest`: `blood check`, `blood lint src/` with zero findings, Blood unit tests,
  native x86_64 build, shell integration assertions and a coreutils conformance run that also
  covers odd file names (spaces, quotes, a leading dash, a hidden name), symlinks and
  permission-denied paths.

Left over from this phase, all doable with what Blood 0.0.28 already exposes:

| Item | Why | Where |
| --- | --- | --- |
| `bhead`/`btail --follow` / `-s` | `tail -f` needs a polling loop over a clock the tool does not own (BUGS B12); `btail -f` now explains this and exits 2 | `src/head.blood` |
| `brm -rv` per-file listing | `brm -v` names the tree, not each file inside it (BUGS B9) | `src/fsops.blood` |
| grow the conformance harness further | each new check is a bug that cannot come back | `tests/conformance.sh` |

Exit criterion: no `OPEN` item left in [BUGS.md](BUGS.md) for the existing tools except those
blocked by the standard library.

## Phase 1 — more coreutils-style tools (shipped)

Each one reuses an existing module or adds a small one, keeps `--help`, the error shape and the
0/1/2 codes, and lands with Blood tests, integration assertions and conformance checks.

Feasible with today's `std`:

| Tool | What it needs | Status |
| --- | --- | --- |
| `brealpath` | `std.sys.Fs.resolve`, with a lexical fold for a missing middle | shipped |
| `btee` | `Fs.open(WriteOnly)` + `write_all` beside `out` | shipped |
| `bcut` | field/byte range selection over one stream | shipped |
| `bsort` | line buffering, a comparison on `str`, byte order by default | shipped (`-r`, `-n`, `-u`) |
| `buniq` | adjacent-line comparison, `-c` | shipped (`-c`, `-d`, `-u`) |
| `btr` | byte translation table | shipped (`-d`, ranges, escapes) |
| `bseq` | integer formatting | shipped (`-s`, first/step/last) |
| `bnl` (number lines) | counting reader | shipped (`-b`, `-w`, `-s`) |
| `bdate` | `std.time` formatting; RFC 3339 output only | partly ready, format surface to check |
| `bfind` | `Fs.list` recursion with name/size/kind tests | shipped (`-name`, `-type`, `-maxdepth`) |
| `bdu` | `Fs.stat` sizes per tree; the block count is BLOCKED | sizes only |
| `bsha256` / `bmd5` | a hash in `std` | not available — do not promise |

Not offered while Blood blocks them: `bchmod`, `bchown`, `bln` (no `chmod_at`/`chown_at`/
`symlink_at`; BUGS B7), `bls -s` (B2), `buname` from `uname(2)` (B4).

## Phase 2 — userspace libraries other Blood projects can use (documented)

The tool code already splits into pure helpers that know nothing about a CLI, and each group is an
importable module documented in [LIBRARIES.md](LIBRARIES.md) with the capability it needs:

| Module | Contents | Today |
| --- | --- | --- |
| `path` | `dirname_of`, `basename_of`, `join_path`, `parent_path`, normalising without I/O | `src/paths.blood`, `src/args.blood` |
| `text` | word splitting, line iteration, byte-order name comparison, field cutting | `src/args.blood`, `src/wc.blood` |
| `listfmt` | `LsEntry` order, kind letters, mode strings, human sizes, colour mapping | `src/fmt.blood`, `src/ls.blood` |
| `bytes` | chunked counting and slicing (`WcCount`, `head_cut`, `tail_start`) | `src/wc.blood`, `src/head.blood` |
| `io` | `out`/`err`/`write_bytes`, the stdin readers, the `tool: reason 'path'` formatter | `src/io.blood` |

Exit criterion: a second Blood project can `blood add` the module for one of these jobs and get
tests with it, and `blood-linux` itself uses the same code (no fork in the road). What is still
missing for that criterion is a published package version other projects can depend on and a
consumer outside this repository — the surface itself is documented and tested.

## Phase 3 — kernel-adjacent work, only when Blood gains the capability

Nothing here is started speculatively. Each item is listed with the Blood change that unlocks it:

| Idea | Unlocked by |
| --- | --- |
| `buname` on `uname(2)`, dropping the `/proc` fallback | a safe std wrapper for `uname(2)` (BUGS B4) |
| `bstat` with uid, gid, atime, blocks, and `bls -s` | those fields on `std.sys.Stat` (BUGS B1, B2) |
| `-F` marks for fifos and sockets | finer `std.sys.FileKind` (BUGS B3) |
| `bln`, `bchmod`, `bchown` | `symlink_at`, `chmod_at`, `chown_at` on `std.sys.Fs` (BUGS B7) |
| `bsleep` reporting an interrupted sleep | a sleep that returns remaining time or `EINTR` (BUGS B5) |
| a `/proc`-reading process list (ps-shaped) | nothing new in Blood; `/proc` is plain files — a deliberate scope decision, not a capability blocker |
| namespaces, mounts, cgroups, modules | not a user-space toolbox; never |

## Non-goals

- Foreign code, bindings or a `.Ffi` capability beyond what a future phase explicitly takes in the
  standard library, never in tool code.
- Anything network-shaped (sockets, DNS, HTTP clients) and anything AI-shaped.
- Kernel support claims: this is a toolbox, it loads nothing and mounts nothing.
- Locale-aware collation: byte order everywhere, so output is identical on every machine.
- Faking a blocked feature. A field the library cannot read is a documented gap, not a zero.
