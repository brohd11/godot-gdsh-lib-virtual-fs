extends "res://addons/_lib/gdsh_lib/virtual_fs/src/fs_command.gd"

static func get_command_name() -> String:
	return "cat"

static func get_self_command_data() -> Dictionary:
	return _command_data({&"help": "Read a virtual text file verbatim.\nUsage: cat <path> (or pipe a path into cat)", &"positional_count": "min:0,max:1"})

func _execute(ctx):
	if not _require_provider(ctx): return ExitCode.FAIL
	var path:String = positional_args[0] if not positional_args.is_empty() else ctx.stdin.strip_edges().get_slice("\n", 0)
	if path.is_empty():
		ctx.append_error("No file path provided.")
		return ExitCode.FAIL
	var read = ctx.read_file(path)
	if _failed(ctx, read): return ExitCode.FAIL
	ctx.write_output(read.text)
	return ExitCode.OK
