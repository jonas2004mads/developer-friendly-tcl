# developer-friendly-tcl

[![CI](https://github.com/jonas2004mads/developer-friendly-tcl/actions/workflows/ci.yml/badge.svg)](https://github.com/jonas2004mads/developer-friendly-tcl/actions/workflows/ci.yml)

`devtcl` is a pure-Tcl toolkit for the parts of a project you would rather not
write again: `.env` files, logging, command-line flags, JSON, tests and basic
static checks.

Tcl has good building blocks, but a new project usually means combining several
extensions or copying boilerplate. `devtcl` puts sensible defaults in one small
library and one command, with no dependencies beyond Tcl itself.

## Requirements

Tcl 8.6 or later, including 9.0, with the bundled `tcltest` package.

## Quickstart

```sh
git clone https://github.com/jonas2004mads/developer-friendly-tcl.git
cd developer-friendly-tcl
tclsh bin/devtcl init ../my-app
tclsh bin/devtcl test ../my-app
```

On Linux and macOS you can link the command into a directory on your `PATH`:

```sh
ln -s "$PWD/bin/devtcl" ~/.local/bin/devtcl
```

To use the library, add `lib` to `auto_path` (or to the `TCLLIBPATH`
environment variable):

```tcl
lappend auto_path /path/to/developer-friendly-tcl/lib
package require devtcl

::devtcl::log::info "server started" port 8080
```

Modules also load separately, for example `package require devtcl::json`.

## Command line

| Command | Purpose |
| --- | --- |
| `devtcl init <dir>` | Create a starter project. Never overwrites files. |
| `devtcl test [path]` | Run `tests/*.test.tcl`, or one test file. |
| `devtcl check [path]` | Check `.tcl` files below a directory, or one file. |
| `devtcl version` | Show the version. |
| `devtcl --help` | Show help. `devtcl <command> --help` also works. |

Exit codes: `0` success, `1` failed tests, findings or errors, `2` bad usage.

```console
$ devtcl test
ok    app.test.tcl (6 passed)
ok    check.test.tcl (7 passed)
ok    cli.test.tcl (21 passed)
ok    env.test.tcl (12 passed)
ok    json.test.tcl (33 passed)
ok    log.test.tcl (8 passed)
ok    result.test.tcl (4 passed)

7 files: 91 passed, 0 failed, 0 skipped
```

`devtcl check` prints `file:line: [rule] message`:

| Rule | Finds |
| --- | --- |
| `unbalanced` | Unclosed braces, brackets or quotes, and extra close braces |
| `trailing-whitespace` | Spaces or tabs at the end of a line |
| `missing-provide` | Files under `lib/` that define procs but no package |
| `unbraced-expr` | `expr $a + 1` instead of `expr {$a + 1}` |
| `unbraced-condition` | `if $x` or `while $x` without braces |
| `eval` | `eval`, where `{*}` is usually safer |

The checks are heuristics, not a full parser. Add `;# devtcl:ignore` to a line
to silence it.

## API

### `::devtcl::env`

| Proc | Result |
| --- | --- |
| `parse text` | Dictionary of the values in `.env` text |
| `parse_file path` | The same, from a file |
| `load ?path? ?-override boolean?` | Parse a file and copy it to `::env` |
| `get key ?default?` | One environment variable |

Existing variables win unless `-override 1` is given. Values are never
evaluated or interpolated. Quoted values must fit on one line.

### `::devtcl::log`

`debug`, `info`, `warn` and `error` take a message and optional `key value`
pairs. `configure` accepts:

| Option | Values |
| --- | --- |
| `-level` | `DEBUG`, `INFO` (default), `WARN`, `ERROR` |
| `-channel` | Any writable channel (default `stderr`) |
| `-color` | `auto` (default), `always`, `never` |

`auto` colors terminals and honors `NO_COLOR`. Tcl 8.6 on Windows gives no way
to detect a console, so use `-color always` there if you want color.

### `::devtcl::cli`

```tcl
set spec {
    name greet
    description "Print a greeting."
    options {
        {name verbose short v help "More output"}
        {name port short p type value default 8080 help "Port"}
    }
    positionals {{name who help "Who to greet"}}
}
set parsed [::devtcl::cli::parse $spec $argv]
if {[dict get $parsed help]} {
    puts [::devtcl::cli::help $spec]
    exit
}
puts [dict get $parsed options port]
```

`parse` returns a dictionary with `command`, `options`, `args` and `help`. Bad
input is an error with the errorcode `DEVTCL CLI USAGE`. Subcommands go in a
`commands` dictionary; see [examples/server.tcl](examples/server.tcl).

### `::devtcl::json`

| Proc | Result |
| --- | --- |
| `decode ?-typed? ?-null value? text` | Tcl data |
| `encode value ?schema?` | JSON text |
| `encode_typed value` | JSON text from `decode -typed` data |

Tcl values have no types, so lists and dictionaries need a schema. Scalars
without one are encoded by how they look: `42` becomes a number and `007` a
string.

```tcl
::devtcl::json::encode {name demo zip 0123 ports {80 443}} {
    object {zip string ports {array number}}
}
# {"name":"demo","zip":"0123","ports":[80,443]}
```

To change a document without losing type information, use `decode -typed` and
`encode_typed`, which work on `{type value}` pairs.

Parse errors say where the problem is:

```text
invalid JSON at position 18 (line 1, column 19): expected "," or "]", got "}"
```

### `::devtcl::result`

| Proc | Result |
| --- | --- |
| `read_file path` | Contents of a UTF-8 file |
| `write_file path content` | Writes UTF-8 through a temporary file and rename |
| `format_error message ?options? ?trace?` | Readable text for a caught error |

## Examples

```console
$ tclsh examples/server.tcl start --port 9000 -v
2027-01-01T20:30:53Z DEBUG options parsed count=2
2027-01-01T20:30:53Z INFO  server started name="demo app" port=9000
```

[examples/json_config.tcl](examples/json_config.tcl) reads, changes and
re-encodes JSON.

## Contributing

1. Open an [issue](https://github.com/jonas2004mads/developer-friendly-tcl/issues)
   first for larger changes.
2. Keep the code pure Tcl, and give public procs a header comment.
3. Add tests for new behavior.
4. Run `tclsh bin/devtcl test` and `tclsh bin/devtcl check` before you open a
   pull request.

## License

[MIT](LICENSE)
