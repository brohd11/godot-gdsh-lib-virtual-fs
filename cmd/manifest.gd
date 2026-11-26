extends RefCounted
## Export roots; GDSh.Load skips manifests when discovering commands.
const VirtualFilesystem = preload("res://addons/_lib/gdsh_lib/virtual_fs/src/virtual_fs.gd")
const Memory = preload("res://addons/_lib/gdsh_lib/virtual_fs/src/memory_virtual_fs.gd")
const Binding = preload("res://addons/_lib/gdsh_lib/virtual_fs/src/gdsh_binding.gd")
const COMMANDS = [
	preload("res://addons/_lib/gdsh_lib/virtual_fs/cmd/cat/cat.gd"),
	preload("res://addons/_lib/gdsh_lib/virtual_fs/cmd/ls/ls.gd"),
	preload("res://addons/_lib/gdsh_lib/virtual_fs/cmd/find/find.gd"),
	preload("res://addons/_lib/gdsh_lib/virtual_fs/cmd/scan/scan.gd"),
	preload("res://addons/_lib/gdsh_lib/virtual_fs/cmd/pwd/pwd.gd"),
	preload("res://addons/_lib/gdsh_lib/virtual_fs/cmd/realpath/realpath.gd"),
]
