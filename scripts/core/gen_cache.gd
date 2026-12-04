class_name GenCache
## Data the world generates the same way every launch (from fixed seeds and
## constants: the ground's height map and site mask, the vegetation field,
## the foothill collider's heights) kept under user://gen_cache/ so the next
## launch reads it back instead of making it again.
##
## An entry is keyed by its name, the engine version and the MD5 of the
## scripts that make it (`sources`): editing any of them makes a new entry.
## If a source can't be read (an exported build without script text) nothing
## is cached. Entries carry the MD5 of their payload and are written to a
## temporary file and renamed, so a half-written or damaged one is never used
## (several game processes may start at once). `--no-gen-cache` bypasses it.
##
## `make` returns a Dictionary of Variants (Images, packed arrays, numbers);
## `get_or_make` returns the same Dictionary, from disk or freshly made.

const DIR := "user://gen_cache"
## Bumped when the file layout changes.
const FORMAT := 1

static var _source_md5 := {}
static var hits := 0
static var misses := 0


static func get_or_make(name: String, sources: PackedStringArray, make: Callable) -> Dictionary:
	var key := _key(name, sources)
	if key.is_empty():
		return make.call()
	var path := DIR.path_join("%s-%s.bin" % [name, key])
	var cached := _read(path)
	if not cached.is_empty():
		hits += 1
		return cached
	misses += 1
	var made: Dictionary = make.call()
	_write(path, made, name)
	return made


## An Image as plain values (exact: raw data, format, mipmaps).
static func pack_image(image: Image) -> Dictionary:
	return {"w": image.get_width(), "h": image.get_height(), "format": image.get_format(),
		"mipmaps": image.has_mipmaps(), "data": image.get_data()}


static func unpack_image(packed: Dictionary) -> Image:
	return Image.create_from_data(packed.w, packed.h, packed.mipmaps, packed.format, packed.data)


static func _key(name: String, sources: PackedStringArray) -> String:
	if "--no-gen-cache" in OS.get_cmdline_user_args():
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(("%s|%d|%s" % [name, FORMAT, Engine.get_version_info().string]).to_utf8_buffer())
	for source in sources:
		var md5 := _md5_of(source)
		if md5.is_empty():
			return ""
		ctx.update(md5.to_utf8_buffer())
	return ctx.finish().hex_encode().substr(0, 16)


static func _md5_of(path: String) -> String:
	if _source_md5.has(path):
		return _source_md5[path]
	var md5 := ""
	if FileAccess.file_exists(path):
		md5 = FileAccess.get_md5(path)
	_source_md5[path] = md5
	return md5


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var stored_md5 := f.get_pascal_string()
	var payload := f.get_buffer(f.get_length() - f.get_position())
	f.close()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(payload)
	if ctx.finish().hex_encode() != stored_md5:
		return {}
	var value: Variant = bytes_to_var(payload)
	return value if value is Dictionary else {}


static func _write(path: String, value: Dictionary, name: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var payload := var_to_bytes(value)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(payload)
	var temp := "%s.%d.tmp" % [path, OS.get_process_id()]
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		return
	f.store_pascal_string(ctx.finish().hex_encode())
	f.store_buffer(payload)
	f.close()
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return
	# Older entries of the same name (made by sources since edited) go.
	var dir := DirAccess.open(DIR)
	if dir:
		for file in dir.get_files():
			if file.begins_with(name + "-") and file.ends_with(".bin") and DIR.path_join(file) != path:
				dir.remove(file)
