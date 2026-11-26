# VirtualFS

A read-only virtual filesystem and GDSh command package. The filesystem core has
no GDSh dependency and never reads physical files. Hosts supply text and decide
access; the shell only sees Unix-style virtual paths.

This version requires the filesystem-provider hook in GDSh main. It does not
change any commands until the host explicitly loads them.

## Build and attach a tree

```gdscript
const MemoryFS = preload("res://addons/_lib/gdsh_lib/virtual_fs/src/memory_virtual_fs.gd")
const Binding = preload("res://addons/_lib/gdsh_lib/virtual_fs/src/gdsh_binding.gd")

var fs = MemoryFS.new()
fs.add_directory("/home")
fs.add_file("/home/readme.txt", "Welcome.\n")
fs.add_file("/home/clue.txt", "A known path can be read.", false, true)
fs.add_directory("/archive", true, false)
fs.add_file("/archive/report.txt", "Restricted text.")

var ctx = GDSh.Context.new()
var attached = Binding.attach(ctx, fs, "/home")
assert(attached.ok)
ctx.load_package("res://addons/_lib/gdsh_lib/virtual_fs")
```

`attach` validates the starting directory, sets `ctx.cwd`, and binds the provider
in `ctx.host_data["filesystem"]`. It does not register or remove commands. To
choose commands individually, load their files instead of the entire package:

```gdscript
ctx.load("res://addons/_lib/gdsh_lib/virtual_fs/cmd/cat/cat.gd")
```

The host is responsible for selecting other commands and their availability.
Package/command loading continues to use trusted resource paths, independently
of the virtual working directory.

## Core API

Extend `src/virtual_fs.gd` to implement a different backing store. Its default
`resolve` implements case-sensitive Unix paths with relative paths, `.`, `..`,
repeated slashes, and root clamping. Resource schemes, backslashes, and NUL
characters are rejected. Empty paths resolve to the working directory. There
are no symlinks or physical mounts. Trailing slashes normalize away.

Every operation returns a dictionary containing `ok: bool`, `error: int`
(a Godot `Error`), and `message: String`. Success adds the following fields:

| Method | Success fields |
| --- | --- |
| `resolve(path, cwd="/")` | `path`: canonical absolute virtual path |
| `stat(path)` | `path`, `name`, `kind` (`file` or `directory`), `readable`, `discoverable` |
| `list_dir(path)` | `path`, `entries`: an array of the same entry metadata |
| `read_text(path)` | `path`, `text` |
| `walk(path="/")` | `entries`: visible descendants, sorted by path |

`file_exists(path)` and `dir_exists(path)` inspect `stat`; they do not require
read permission on the final entry. They do require access through its parents.
`walk` never descends into a locked directory. A known hidden directory can be
used explicitly as its root if it is readable.

`memory_virtual_fs.gd` adds host-only authoring methods:

- `add_directory(path, discoverable=true, readable=true)`
- `add_file(path, text, discoverable=true, readable=true)`
- `set_access(path, discoverable, readable)`

Parents must exist. Re-adding an entry of the same kind updates it; replacing a
directory with a file or a file with a directory fails. The root always exists.
No shell command exposes these authoring methods.

## Access rules

| Discoverable | Readable | Behaviour |
| --- | --- | --- |
| true | true | Listed and readable |
| false | true | Omitted from listings, searches, and completion; readable by known path |
| true | false | Listed, but reading/traversing returns `ERR_UNAUTHORIZED` |
| false | false | Concealed; direct access returns `ERR_FILE_NOT_FOUND` |

For directories, `readable` controls both traversal and listing. A locked parent
blocks its descendants even if they have permissive defaults. Dot-prefixed names
do not receive extra rules: the discoverable flag controls their visibility too.

The in-memory provider accepts `access_policy(path, defaults) -> Dictionary`.
`defaults` is a metadata copy containing `kind`, `discoverable`, and `readable`.
Return either flag to override it, or `{}` to keep the defaults. Content is not
passed to the callback. Invalid policy results deny access. Decisions are
evaluated on each operation rather than cached.

```gdscript
var access_state = {"archive_access": false}
fs.access_policy = func(path: String, _defaults: Dictionary) -> Dictionary:
    if path == "/archive":
        return {"readable": access_state.archive_access}
    return {}

# A host-owned login or progression action can change this later.
access_state.archive_access = true
```

Credentials, identity, unlock rules, and persistence belong to the host. Shell
variables do not change this state. Revoking access to the current directory
causes subsequent operations there to fail; `cd /` can recover if root is allowed.

## Commands and shell features

| Command | Purpose |
| --- | --- |
| `cat <path>` | Read text; with no argument, use a path from stdin |
| `ls [path]` | List discoverable entries; supports `-r`, `-d`, `-f`, and `--ext=` |
| `find <name or glob>` | Recursively find discoverable files below cwd; supports `--ext=` |
| `scan <pattern> [paths...]` | Search readable text; supports `-E`, `-i`, and `--ext=` |
| `pwd` | Print the virtual cwd |
| `realpath <path>` | Print an existing entry's canonical virtual path |

Use `<command> --help` for details. Unlike the developer utils `scan`, this scans
all virtual text by default and does not discard comment lines. `pwd` and
`realpath` never globalize paths. The commands report an error if no provider is
attached, rather than reading physical files. Text-only utilities such as
`grep`, `count`, `head`, `tail`, and `str` can still be loaded from utils.

GDSh's `cd`, file tests (`[ -e path ]`, `[ -f path ]`, `[ -d path ]`), path
completion, `<` redirection, and enabled `source`/`gdsh` script commands use the
provider. `source` still requires a `#!gdsh` header; `gdsh` requires a `.gdsh`
extension. Output redirections fail before the command executes because this
provider interface is read-only. The existing `discard` and `/dev/null` sinks
remain available. Provider errors never fall back to the physical filesystem.

## Context resets

Child contexts and completion requests share the provider reference. A console's
`new_ctx` creates a new root, so its factory must attach the existing provider:

```gdscript
func make_context(fs):
    var ctx = GDSh.Context.new()
    assert(Binding.attach(ctx, fs).ok)
    ctx.load_package("res://addons/_lib/gdsh_lib/virtual_fs")
    return ctx

var console = GDSh.TerminalConsole.new(make_context(fs))
console.context_factory = func(): return make_context(fs)
```

This resets shell variables and cwd while preserving host access state. Hosts
may choose a different lifetime or save that state themselves.

## Tests

```sh
python3 addons/_lib/gdsh_lib/virtual_fs/_export_ignore/test/run_headless.py --godot /path/to/godot
```

The runner first loads the core without GDSh, then creates an isolated project
containing VirtualFS, GDSh, and GDSh's `util_r` dependency. It covers path handling, access rules, commands,
completion, script reads, redirection containment, host policy changes, and
console resets. Tests use fixtures, not game lore or login mechanics.
Add `--export` to run the same checks from a PCK with binary scripts (requires
the Godot Linux export templates).
