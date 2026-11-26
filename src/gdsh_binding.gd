extends RefCounted
## Attaching a provider does not register commands or change their availability.


static func attach(context, filesystem, start_directory:String = "/") -> Dictionary:
	var path:Dictionary = filesystem.resolve(start_directory, "/")
	if not path.ok:
		return path
	var listing:Dictionary = filesystem.list_dir(path.path)
	if not listing.ok:
		return listing
	context.host_data["filesystem"] = filesystem
	context.cwd = path.path
	return {"ok": true, "error": OK, "message": "", "path": path.path}
