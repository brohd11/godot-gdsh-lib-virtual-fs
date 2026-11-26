extends SceneTree

const Memory = preload("res://addons/_lib/gdsh_lib/virtual_fs/src/memory_virtual_fs.gd")
const Binding = preload("res://addons/_lib/gdsh_lib/virtual_fs/src/gdsh_binding.gd")
const Manifest = preload("res://addons/_lib/gdsh_lib/virtual_fs/cmd/manifest.gd")
const PACKAGE := "res://addons/_lib/gdsh_lib/virtual_fs"
var _failures := 0
var _checks := 0

class Consume extends GDSh.CommandBase:
	static func get_command_name(): return "consume"
	static func get_self_command_data(): return _command_data({&"positional_count": 0})
	func _get_commands(): return {}
	func _execute(ctx):
		ctx.write_output(ctx.stdin)
		return ExitCode.OK


class FileFlags extends GDSh.CommandBase:
	var file_flag := ""
	var dir_flag := ""
	static func get_command_name(): return "file_flags"
	static func get_self_command_data(): return _command_data({&"positional_count": 1})
	func _get_commands(): return {}
	func _get_flags():
		var options = Options.new()
		options.add_option("--file=", {&"flag_completion": {"type": FlagType.FILE}})
		options.add_option("--dir=", {&"flag_completion": {"type": FlagType.DIR}})
		return options.get_options()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok:bool, label:String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: " + label)


func _fixture():
	var fs = Memory.new()
	fs.add_directory("/home")
	fs.add_directory("/home/guest")
	fs.add_file("/home/guest/readme.txt", "signal alpha\nordinary\nsignal omega\n")
	fs.add_file("/home/guest/.clue.txt", "buried", false, true)
	fs.add_file("/home/guest/locked.txt", "LOCKED_CONTENT", true, false)
	fs.add_file("/empty.txt", "")
	fs.add_file("/with space.txt", "space")
	fs.add_directory("/archive", true, false)
	fs.add_file("/archive/report.txt", "archive signal")
	fs.add_file("/archive/run.gdsh", "#!gdsh\necho authorized")
	fs.add_directory("/sealed", false, false)
	fs.add_file("/sealed/secret.txt", "concealed signal")
	fs.add_file("/boot.gdsh", "#!gdsh\ncounter = sourced\necho source-ok")
	fs.add_file("/tool.gdsh", "echo child-ok")
	return fs


func _context(fs):
	var ctx = GDSh.Context.new()
	_check(Binding.attach(ctx, fs).ok, "provider attaches at root")
	_check(ctx.scopes.is_empty(), "attaching does not select commands")
	ctx.load_package(PACKAGE)
	ctx.scopes["consume"] = {"script": Consume}
	ctx.scopes["file_flags"] = {"script": FileFlags}
	return ctx


func _execute(text:String, ctx):
	ctx.stdout = ""
	ctx.stderr = ""
	ctx.exit_requested = false
	await GDSh.Execute.execute_command_multiline(text, ctx)
	return ctx


func _run() -> void:
	var fs = _fixture()
	_test_core(fs)
	await _test_commands(fs)
	if root.has_node("MusicPlayer"): root.get_node("MusicPlayer").stop()
	print("VIRTUAL FS: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_core(fs) -> void:
	for example:Array in [
		["../guest/./readme.txt", "/home/guest", "/home/guest/readme.txt"],
		["../../../../", "/home", "/"], ["//home///guest/", "/", "/home/guest"],
		["", "/home/guest", "/home/guest"], ["/empty.txt", "/home/guest", "/empty.txt"],
	]:
		_check(fs.resolve(example[0], example[1]).path == example[2], "Unix resolution: " + example[0])
	for invalid:String in ["res://project.godot", "user://save", "C:\\file", "file://tmp/test"]:
		_check(not fs.resolve(invalid).ok, "reject non-virtual path: " + invalid)
	_check(not fs.resolve("relative", "relative-cwd").ok, "cwd must be absolute")
	_check(fs.file_exists("/empty.txt") and fs.read_text("/empty.txt").text == "", "empty files are readable")
	_check(fs.dir_exists("/") and not fs.file_exists("/"), "file and directory kinds differ")
	_check(not fs.read_text("/home").ok and not fs.list_dir("/empty.txt").ok, "wrong-kind operations fail")
	_check(not fs.stat("/Home").ok, "virtual paths are case sensitive")
	_check(not fs.add_file("/absent/file", "text").ok, "host authoring requires a directory parent")
	_check(not fs.add_file("/home", "text").ok, "host cannot replace a directory with a file")
	_check(fs.add_file("/empty.txt", "updated").ok and fs.read_text("/empty.txt").text == "updated",
		"host can update file contents")
	_check(fs.read_text("/home/guest/.clue.txt").text == "buried", "known hidden paths remain readable")
	var names:Array = fs.list_dir("/home/guest").entries.map(func(entry): return entry.name)
	_check(not names.has(".clue.txt") and names.has("locked.txt"), "visibility differs from readability")
	_check(fs.stat("/home/guest/locked.txt").ok and fs.read_text("/home/guest/locked.txt").error == ERR_UNAUTHORIZED,
		"visible locked files have metadata but deny reads")
	_check(fs.stat("/sealed").error == ERR_FILE_NOT_FOUND
		and fs.read_text("/sealed/secret.txt").error == ERR_FILE_NOT_FOUND, "concealed entries appear absent")
	_check(fs.stat("/archive/report.txt").error == ERR_UNAUTHORIZED, "locked ancestors block descendants")
	var paths:Array = fs.walk().entries.map(func(entry): return entry.path)
	_check(paths.has("/archive") and not paths.has("/archive/report.txt")
		and not paths.has("/sealed") and not paths.has("/home/guest/.clue.txt"), "walk obeys listing and ancestor access")
	_check(fs.set_access("/empty.txt", false, false).ok and not fs.file_exists("/empty.txt"), "host can conceal a node")
	fs.set_access("/empty.txt", true, true)


func _test_commands(fs) -> void:
	var state := {"logged_in": false}
	fs.access_policy = func(path:String, _defaults:Dictionary):
		if path == "/archive": return {"readable": state.logged_in}
		if path == "/sealed": return {"discoverable": state.logged_in, "readable": state.logged_in}
		return {}
	var ctx = _context(fs)
	var examples := {
		"pwd": "/\n", "cd /home/guest; pwd": "/home/guest\n",
		"cat readme.txt": "signal alpha\nordinary\nsignal omega\n",
		"cat .clue.txt": "buried\n", "realpath ../guest/readme.txt": "/home/guest/readme.txt\n",
		"[ -f readme.txt ] && echo file": "file\n", "[ -d .. ] && echo directory": "directory\n",
		"[ -e /archive ] && echo exists": "exists\n", "cat readme.txt | consume": "signal alpha\nordinary\nsignal omega\n",
		"consume < readme.txt": "signal alpha\nordinary\nsignal omega\n",
		"f(){ consume < readme.txt }; f": "signal alpha\nordinary\nsignal omega\n",
		"(cat readme.txt)": "signal alpha\nordinary\nsignal omega\n",
		"echo $(cat .clue.txt)": "buried\n", "source /boot.gdsh": "source-ok\n",
		"gdsh /tool.gdsh": "child-ok\n", "/tool.gdsh": "child-ok\n",
	}
	for text:String in examples:
		await _execute(text, ctx)
		_check(ctx.exit_code == 0 and ctx.stdout == examples[text], "execute: " + text + " | " + ctx.stderr)
	_check(ctx.variables.get("$counter") == "sourced", "source updates parent variables")
	for text:String in ["cat locked.txt", "cd /archive", "cat /archive/report.txt", "cat /sealed/secret.txt",
		"source /archive/run.gdsh",
		"[ -f /sealed/secret.txt ]", "cat res://project.godot", "consume < res://project.godot",
		"source res://addons/_lib/gdsh/_export_ignore/test/fixtures/hello.gdsh",
		"gdsh res://addons/_lib/gdsh/_export_ignore/test/fixtures/hello.gdsh"]:
		await _execute(text, ctx)
		_check(ctx.exit_code != 0, "deny: " + text)
	await _execute("ls /home/guest", ctx)
	_check(ctx.stdout == "locked.txt\nreadme.txt\n", "ls lists visible locked entries without hidden paths")
	await _execute("ls / -r -f", ctx)
	_check(ctx.exit_code == 0 and not ctx.stdout.contains(".clue") and not ctx.stdout.contains("report.txt")
		and not ctx.stdout.contains("sealed"), "recursive ls preserves containment")
	await _execute("find '*.txt'", ctx)
	_check(ctx.exit_code == 0 and not ctx.stdout.contains(".clue") and not ctx.stdout.contains("report.txt"), "find only enumerates discoverable files")
	await _execute("scan signal /", ctx)
	_check(ctx.exit_code == 0 and ctx.stdout.contains("/home/guest/readme.txt:1:signal alpha")
		and not ctx.stdout.contains("archive") and not ctx.stdout.contains("sealed")
		and not ctx.stdout.contains("LOCKED_CONTENT"), "scan never reads locked or concealed descendants")
	await _execute("scan -i -E '^SIGNAL' /home/guest --ext=txt", ctx)
	_check(ctx.exit_code == 0 and ctx.stdout.count("readme.txt:") == 2, "scan regex, case and extension flags")
	_test_completion(ctx)
	await _test_redirections(ctx)
	var child = GDSh.Context.new_ctx("child", ctx, true)
	_check(child.host_data.filesystem == fs, "subshell contexts share the same provider")
	ctx.variables["$logged_in"] = true
	_check(not ctx.read_file("/archive/report.txt").ok, "shell variables do not grant host access")
	state.logged_in = true
	await _execute("cat /archive/report.txt", ctx)
	_check(ctx.exit_code == 0 and ctx.stdout == "archive signal\n", "host login changes take effect without rebuilding contexts")
	await _execute("source /archive/run.gdsh", ctx)
	_check(ctx.exit_code == 0 and ctx.stdout == "authorized\n", "a denied source attempt does not prevent execution after access is granted")
	await _execute("cd /archive", ctx)
	state.logged_in = false
	await _execute("cat report.txt", ctx)
	_check(ctx.exit_code != 0, "revoking access blocks reads from an existing cwd")
	await _execute("cd /", ctx)
	_check(ctx.exit_code == 0 and ctx.cwd == "/", "a permitted root remains reachable after access revocation")
	state.logged_in = true
	var choices = GDSh.Completion.new("cat /sealed/", ctx).get_completions()
	_check(choices.has("secret.txt"), "completion immediately follows updated host policy")
	var console = GDSh.TerminalConsole.new(_context(fs))
	console.context_factory = func(): return _context(fs)
	root.add_child(console)
	await console.execute("temporary = value")
	await console.execute("new_ctx")
	_check(not console.context.variables.has("$temporary") and console.context.host_data.filesystem == fs
		and console.context.read_file("/archive/report.txt").ok, "new_ctx factory preserves provider and host access state")
	console.free()
	var unbound = GDSh.Context.new()
	unbound.load_package(PACKAGE)
	await _execute("cat res://project.godot", unbound)
	_check(unbound.exit_code != 0 and unbound.stderr.contains("No filesystem provider"), "package commands require an attached provider")
	unbound.host_data["filesystem"] = RefCounted.new()
	_check(not unbound.read_file("res://project.godot").ok, "invalid providers cannot trigger native fallback")
	var selected = GDSh.Context.new()
	Binding.attach(selected, fs)
	selected.load(PACKAGE + "/cmd/cat/cat.gd")
	_check(selected.scopes.has("cat") and not selected.scopes.has("find"), "hosts can register commands individually")


func _test_completion(ctx) -> void:
	for text:String in ["cat /home/guest/", "consume < /home/guest/", "./"]:
		var request = GDSh.Completion.new(text, ctx)
		var choices = request.get_completions()
		_check(choices.has("readme.txt") and not choices.has(".clue.txt"), "completion visibility: " + text)
		_check(request.context.host_data.filesystem == ctx.host_data.filesystem, "completion shares provider")
	for text:String in ["cat /archive/", "cd /archive/", "consume < /sealed/"]:
		var choices = GDSh.Completion.new(text, ctx).get_completions()
		_check(not choices.has("report.txt") and not choices.has("secret.txt"), "completion cannot enumerate locked paths: " + text)
	var output = GDSh.Completion.new("echo text > /home/guest/", ctx).get_completions()
	_check(not output.has("readme.txt"), "read-only redirection completion excludes file write targets")
	var spaces = GDSh.Completion.new("cat /", ctx).get_completions()
	_check(spaces.has("with space.txt") and str(spaces["with space.txt"]).contains('"'), "completion quotes virtual names with spaces")
	var flags = GDSh.Completion.new("file_flags --file=", ctx).get_completions()
	_check(flags.has("/home/guest/readme.txt") and not flags.has("/home/guest/.clue.txt")
		and not flags.has("/archive/report.txt"), "file flag completion uses the virtual provider")
	flags = GDSh.Completion.new("file_flags --dir=", ctx).get_completions()
	_check(flags.has("/archive") and not flags.has("/sealed"), "directory flag completion follows visibility")
	var cd = GDSh.Completion.new("cd /home/guest/", ctx).get_completions()
	_check(not cd.has("readme.txt"), "cd completion only suggests directories")


func _test_redirections(ctx) -> void:
	var physical := "/tmp/gdsh-vfs-%d.txt" % OS.get_process_id()
	var file := FileAccess.open(physical, FileAccess.WRITE)
	file.store_string("DISK_ONLY")
	file.close()
	var original := FileAccess.get_sha256(physical)
	for text:String in ["cat " + physical, "consume < " + physical]:
		await _execute(text, ctx)
		_check(ctx.exit_code != 0 and not ctx.stdout.contains("DISK_ONLY"), "no physical fallback: " + text)
	for redirect:String in [">", ">>", "2>"]:
		ctx.variables["$marker"] = "original"
		await _execute("marker = changed " + redirect + " " + physical, ctx)
		_check(ctx.exit_code != 0 and ctx.stderr.contains("read-only") and ctx.variables["$marker"] == "original",
			"write rejection happens before command execution: " + redirect)
	_check(FileAccess.get_sha256(physical) == original, "virtual redirects never change physical files")
	await _execute("echo discarded > /dev/null", ctx)
	_check(ctx.exit_code == 0 and ctx.stdout.is_empty(), "discard output remains available")
	await _execute("consume < /dev/null", ctx)
	_check(ctx.exit_code == 0 and ctx.stdout.is_empty(), "discard input remains empty")
	DirAccess.remove_absolute(physical)
