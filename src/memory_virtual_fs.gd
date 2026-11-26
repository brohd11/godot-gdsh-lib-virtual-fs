extends "res://addons/_lib/gdsh_lib/virtual_fs/src/virtual_fs.gd"
## Host-owned tree. Shell users can only read; the host authors nodes and access defaults.
## access_policy(path, defaults) returns optional discoverable/readable boolean overrides.
var access_policy:Callable
var _nodes:Dictionary = {"/": {"kind": "directory", "discoverable": true, "readable": true}}


func add_directory(path:String, discoverable:bool = true, readable:bool = true) -> Dictionary:
	return _put(path, {"kind": "directory", "discoverable": discoverable, "readable": readable})


func add_file(path:String, text:String, discoverable:bool = true, readable:bool = true) -> Dictionary:
	return _put(path, {"kind": "file", "text": text, "discoverable": discoverable, "readable": readable})


func _put(path:String, node:Dictionary) -> Dictionary:
	var resolved = resolve(path)
	if not resolved.ok:
		return resolved
	path = resolved.path
	if _nodes.has(path) and _nodes[path].kind != node.kind:
		return failure(ERR_ALREADY_EXISTS, "A different entry already exists: " + path)
	if path != "/":
		var parent = _nodes.get(path.get_base_dir(), {})
		if parent.get("kind") != "directory":
			return failure(ERR_FILE_NOT_FOUND, "Parent directory does not exist: " + path.get_base_dir())
	_nodes[path] = node.duplicate()
	return success({"path": path})


func set_access(path:String, discoverable:bool, readable:bool) -> Dictionary:
	var resolved = resolve(path)
	if not resolved.ok:
		return resolved
	if not _nodes.has(resolved.path):
		return _missing(resolved.path)
	_nodes[resolved.path].discoverable = discoverable
	_nodes[resolved.path].readable = readable
	return success({"path": resolved.path})


func _access(path:String) -> Dictionary:
	var node:Dictionary = _nodes[path]
	var defaults = {"kind": node.kind, "discoverable": node.discoverable, "readable": node.readable}
	if access_policy.is_valid():
		var overrides = access_policy.call(path, defaults.duplicate())
		if not overrides is Dictionary:
			return {"discoverable": false, "readable": false}
		for key:String in ["discoverable", "readable"]:
			if overrides.has(key):
				defaults[key] = overrides[key] if overrides[key] is bool else false
	return defaults


static func _missing(path:String) -> Dictionary:
	return failure(ERR_FILE_NOT_FOUND, "No such file or directory: " + path)


func _denied(path:String, access:Dictionary) -> Dictionary:
	return failure(ERR_UNAUTHORIZED, "Permission denied: " + path) if access.discoverable else _missing(path)


func _metadata(path:String, access:Dictionary) -> Dictionary:
	return {"name": "/" if path == "/" else path.get_file(), "path": path,
		"kind": _nodes[path].kind, "readable": access.readable, "discoverable": access.discoverable}


func stat(path:String) -> Dictionary:
	var resolved = resolve(path)
	if not resolved.ok:
		return resolved
	path = resolved.path
	var current := "/"
	for part:String in path.split("/", false):
		var access = _access(current)
		if _nodes[current].kind != "directory":
			return failure(ERR_INVALID_PARAMETER, "Not a directory: " + current)
		if not access.readable:
			return _denied(current, access)
		current = current.path_join(part)
		if not _nodes.has(current):
			return _missing(path)
	var access = _access(current)
	if not access.discoverable and not access.readable:
		return _missing(path)
	return success(_metadata(path, access))


func list_dir(path:String) -> Dictionary:
	var info = stat(path)
	if not info.ok:
		return info
	if info.kind != "directory":
		return failure(ERR_INVALID_PARAMETER, "Not a directory: " + info.path)
	if not info.readable:
		return _denied(info.path, info)
	var entries:Array[Dictionary] = []
	for child:String in _nodes:
		if child != "/" and child.get_base_dir() == info.path:
			var access = _access(child)
			if access.discoverable:
				entries.append(_metadata(child, access))
	entries.sort_custom(func(a, b): return a.name < b.name)
	return success({"path": info.path, "entries": entries})


func read_text(path:String) -> Dictionary:
	var info = stat(path)
	if not info.ok:
		return info
	if not info.readable:
		return _denied(info.path, info)
	if info.kind != "file":
		return failure(ERR_FILE_CANT_READ, "Is a directory: " + info.path)
	return success({"path": info.path, "text": _nodes[info.path].text})
