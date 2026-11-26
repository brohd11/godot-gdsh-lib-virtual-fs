extends "res://addons/_lib/gdsh_lib/virtual_fs/src/fs_command.gd"

var recursive_flag := false
var dirs_flag := false
var full_path_flag := false
var ext_flag := ""

static func get_command_name() -> String:
	return "ls"

static func get_self_command_data() -> Dictionary:
	return _command_data({&"help": "List discoverable virtual entries.\nUsage: ls [path] [-r] [-d] [-f] [--ext=txt]", &"positional_count": "min:0,max:1"})

func _get_flags() -> Dictionary:
	var options = Options.new()
	options.add_option("--recursive", {&"short": "r", &"help": "List accessible subdirectories recursively."})
	options.add_option("--dirs", {&"short": "d", &"help": "Show directories only."})
	options.add_option("--full-path", {&"short": "f", &"help": "Print absolute virtual paths."})
	options.add_option("--ext=", {&"help": "Filter files by extension.", &"trailing_char": ""})
	return options.get_options()

func _execute(ctx):
	if not _require_provider(ctx): return ExitCode.FAIL
	var path:String = positional_args[0] if not positional_args.is_empty() else "."
	var listing = ctx.list_directory(path)
	if _failed(ctx, listing): return ExitCode.FAIL
	var entries = listing.entries
	if recursive_flag:
		var walked = _walk(ctx, path)
		if _failed(ctx, walked): return ExitCode.FAIL
		entries = walked.entries
	for entry in entries:
		var directory:bool = entry.kind == "directory"
		if not directory and (dirs_flag or (not ext_flag.is_empty() and entry.name.get_extension() != ext_flag.trim_prefix("."))):
			continue
		var display:String = entry.path if full_path_flag else entry.path.trim_prefix(listing.path.trim_suffix("/") + "/")
		ctx.append_output(display + ("/" if directory else ""))
	return ExitCode.OK
