extends "res://addons/_lib/gdsh_lib/virtual_fs/src/fs_command.gd"

static func get_command_name() -> String:
	return "realpath"

static func get_self_command_data() -> Dictionary:
	return _command_data({&"help": "Resolve an existing virtual path.\nUsage: realpath <path>", &"positional_count": 1})

func _execute(ctx):
	if not _require_provider(ctx): return ExitCode.FAIL
	var info = ctx.stat_path(positional_args[0])
	if _failed(ctx, info): return ExitCode.FAIL
	ctx.append_output(info.path)
	return ExitCode.OK
