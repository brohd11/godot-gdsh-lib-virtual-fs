extends "res://addons/_lib/gdsh_lib/virtual_fs/src/fs_command.gd"
## Unlike the developer utils scan, this searches virtual text, not physical scripts.

var regex_flag := false
var ignore_case_flag := false
var ext_flag := ""

static func get_command_name() -> String:
	return "scan"

static func get_self_command_data() -> Dictionary:
	return _command_data({&"help": "Search readable virtual text, reporting path:line:text.\nUsage: scan <pattern> [paths...] [-E] [-i] [--ext=txt]", &"positional_count": "min:1"})

func _get_flags() -> Dictionary:
	var options = Options.new()
	options.add_option("--regex", {&"short": "E", &"help": "Interpret the pattern as a regular expression."})
	options.add_option("--ignore-case", {&"short": "i", &"help": "Match without case sensitivity."})
	options.add_option("--ext=", {&"help": "Filter files by extension.", &"trailing_char": ""})
	return options.get_options()

func _get_completions(completion:Completion) -> Dictionary:
	return get_flags(true) if positional_arg_index == 0 else super._get_completions(completion)

func _execute(ctx):
	if not _require_provider(ctx): return ExitCode.FAIL
	var pattern:String = positional_args[0]
	var regex:RegEx
	if regex_flag:
		regex = RegEx.new()
		if regex.compile(("(?i)" if ignore_case_flag else "") + pattern) != OK:
			ctx.append_error("Invalid regular expression: " + pattern)
			return ExitCode.FAIL
	var paths:Array = positional_args.slice(1)
	paths.append_array(ctx.stdin.split("\n", false))
	if paths.is_empty(): paths.append(".")
	var files:Dictionary = {}
	for path:String in paths:
		var info = ctx.stat_path(path)
		if _failed(ctx, info): return ExitCode.FAIL
		if info.kind == "file":
			files[info.path] = true
		else:
			var listing = _walk(ctx, path)
			if _failed(ctx, listing): return ExitCode.FAIL
			for entry in listing.entries:
				if entry.kind == "file" and entry.readable:
					files[entry.path] = true
	var names = files.keys()
	names.sort()
	for path:String in names:
		if not ext_flag.is_empty() and path.get_extension() != ext_flag.trim_prefix("."):
			continue
		var read = ctx.read_file(path)
		if _failed(ctx, read): return ExitCode.FAIL
		var number := 0
		for line:String in read.text.split("\n"):
			number += 1
			var matched:bool = regex.search(line) != null if regex_flag else line.containsn(pattern) if ignore_case_flag else line.contains(pattern)
			if matched:
				ctx.append_output("%s:%d:%s" % [path, number, line])
	return ExitCode.OK
