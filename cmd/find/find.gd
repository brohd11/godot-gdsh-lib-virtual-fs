extends "res://addons/_lib/gdsh_lib/virtual_fs/src/fs_command.gd"

var ext_flag := ""

static func get_command_name() -> String:
	return "find"

static func get_self_command_data() -> Dictionary:
	return _command_data({&"help": "Find discoverable files below the current virtual directory.\nUsage: find <name or glob> [--ext=txt]", &"positional_count": 1})

func _get_flags() -> Dictionary:
	var options = Options.new()
	options.add_option("--ext=", {&"help": "Filter files by extension.", &"trailing_char": ""})
	return options.get_options()

func _get_completions(_completion:Completion) -> Dictionary:
	return get_flags(true)

func _execute(ctx):
	if not _require_provider(ctx): return ExitCode.FAIL
	var listing = _walk(ctx, ".")
	if _failed(ctx, listing): return ExitCode.FAIL
	var pattern:String = positional_args[0]
	var glob:bool = pattern.contains("*") or pattern.contains("?")
	var matches := 0
	for entry in listing.entries:
		if entry.kind != "file" or (not ext_flag.is_empty() and entry.name.get_extension() != ext_flag.trim_prefix(".")):
			continue
		if entry.name.matchn(pattern) if glob else entry.name.containsn(pattern):
			ctx.append_output(entry.path)
			matches += 1
	if matches == 0:
		ctx.append_error("No files matched: " + pattern)
	return ExitCode.OK if matches > 0 else ExitCode.FAIL
