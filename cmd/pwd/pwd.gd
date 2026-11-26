extends "res://addons/_lib/gdsh_lib/virtual_fs/src/fs_command.gd"

static func get_command_name() -> String:
	return "pwd"

static func get_self_command_data() -> Dictionary:
	return _command_data({&"help": "Print the current virtual directory.\nUsage: pwd", &"positional_count": 0})

func _execute(ctx):
	if not _require_provider(ctx): return ExitCode.FAIL
	var path = ctx.resolve_path(".")
	if _failed(ctx, path): return ExitCode.FAIL
	ctx.append_output(path.path)
	return ExitCode.OK
