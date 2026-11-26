class_name VirtualFS
extends RefCounted
## Read-only filesystem contract. No GDSh dependency or physical filesystem access.
## Subclasses implement stat, list_dir and read_text, accepting canonical absolute paths.


static func success(values:Dictionary = {}) -> Dictionary:
	return {"ok": true, "error": OK, "message": ""}.merged(values)


static func failure(code:int, message:String) -> Dictionary:
	return {"ok": false, "error": code, "message": message}


func resolve(path:String, cwd:String = "/") -> Dictionary:
	if not cwd.begins_with("/") or _invalid(path) or _invalid(cwd):
		return failure(ERR_INVALID_PARAMETER, "Expected a Unix virtual path: " + path)
	var parts:Array[String] = []
	var joined = path if path.begins_with("/") else cwd + "/" + path
	for part:String in joined.split("/", false):
		if part == ".":
			continue
		if part == "..":
			if not parts.is_empty():
				parts.pop_back()
		else:
			parts.append(part)
	return success({"path": "/" + "/".join(parts)})


static func _invalid(path:String) -> bool:
	if path.contains("://") or path.contains("\\"):
		return true
	for index in path.length():
		if path.unicode_at(index) == 0:
			return true
	return false


func stat(_path:String) -> Dictionary:
	return failure(ERR_UNAVAILABLE, "stat is not implemented")


func list_dir(_path:String) -> Dictionary:
	return failure(ERR_UNAVAILABLE, "list_dir is not implemented")


func read_text(_path:String) -> Dictionary:
	return failure(ERR_UNAVAILABLE, "read_text is not implemented")


func file_exists(path:String) -> bool:
	var result = stat(path)
	return result.ok and result.kind == "file"


func dir_exists(path:String) -> bool:
	var result = stat(path)
	return result.ok and result.kind == "directory"


## Recursion only follows listed, readable directories. Known hidden paths can be roots.
func walk(path:String = "/") -> Dictionary:
	var first = list_dir(path)
	if not first.ok:
		return first
	var entries:Array = []
	var pending:Array = [first]
	while not pending.is_empty():
		var listing:Dictionary = pending.pop_back()
		for entry:Dictionary in listing.entries:
			entries.append(entry)
			if entry.kind == "directory" and entry.readable:
				var children = list_dir(entry.path)
				if children.ok:
					pending.append(children)
	entries.sort_custom(func(a, b): return a.path < b.path)
	return success({"entries": entries})
