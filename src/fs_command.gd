extends "res://addons/_lib/gdsh/src/core/command_base.gd"
## Common adapter helpers. A missing provider is an error, never physical file access.


func _require_provider(ctx) -> bool:
	if ctx.has_filesystem():
		return true
	ctx.append_error("No filesystem provider attached.")
	return false


func _failed(ctx, result:Dictionary) -> bool:
	if result.ok:
		return false
	ctx.append_error(result.message)
	return true


func _get_commands() -> Dictionary:
	return {}


func _get_completions(completion:Completion) -> Dictionary:
	if not completion.context.has_filesystem():
		return {}
	var options = Options.new()
	options.merge(get_flags(true))
	var path = "" if completion.char_before_cursor in ["", " ", "\t", "\n"] else completion.positional_args.back() if not completion.positional_args.is_empty() else ""
	if not path.begins_with("-"):
		options.merge(PathCompletion.files(path, completion.context.cwd, completion.token_before_cursor, completion.context))
	return options.get_options()


func _walk(ctx, path:String) -> Dictionary:
	return ctx.walk_directory(path)
