extends Node

const Catalog = preload("res://scripts/i18n/catalog.gd")
signal asset_updated(asset_key: String)
signal refresh_finished(success: bool)

const LIMIT: int = 16 * 1024 * 1024
var cache_dir: String = "user://asset_cache"
var manifest_url: String = ""
var version: int = -1
var busy: bool = false
var _active: Dictionary = {}
var _textures: Dictionary = {}

func _ready() -> void:
	restore()
	if get_node_or_null("/root/AssetManager") != self:
		return
	manifest_url = OS.get_environment("CARD_ASSET_MANIFEST")
	if manifest_url.is_empty():
		manifest_url = ProjectSettings.get_setting("assets/manifest_url","")
	if not manifest_url.is_empty():
		refresh.call_deferred()
		var interval: int = ProjectSettings.get_setting("assets/refresh_seconds",300)
		if interval > 0:
			var timer: Timer = Timer.new()
			timer.wait_time = interval
			timer.autostart = true
			timer.timeout.connect(refresh)
			add_child(timer)

func restore() -> void:
	var path: String = cache_dir.path_join("index.json")
	if not FileAccess.file_exists(path):
		return
	var doc: Dictionary = _json(FileAccess.get_file_as_bytes(path))
	if doc.get("overrides") is Dictionary and typeof(doc.get("version")) in [TYPE_FLOAT,TYPE_INT]:
		for key: String in doc.overrides:
			if _digest_ok(doc.overrides[key]):
				_active[key] = doc.overrides[key]
		version = int(doc.version)

func _digest_ok(value: Variant) -> bool:
	return value is String and value.length()==64 and value.is_valid_hex_number(false) and not value.begins_with("-") and not value.begins_with("+")

func _json(raw: PackedByteArray) -> Dictionary:
	var parser: JSON = JSON.new()
	if not raw.is_empty() and parser.parse(raw.get_string_from_utf8()) == OK and parser.data is Dictionary:
		return parser.data
	return {}

func _image(raw: PackedByteArray) -> Image:
	if raw.size() < 12 or raw.size() > LIMIT:
		return null
	var img: Image = Image.new()
	var err: Error = ERR_INVALID_DATA
	if raw.slice(0,8).hex_encode()=="89504e470d0a1a0a":
		err = img.load_png_from_buffer(raw)
	elif raw[0]==255 and raw[1]==216:
		err = img.load_jpg_from_buffer(raw)
	elif raw.slice(8,12).get_string_from_ascii()=="WEBP":
		err = img.load_webp_from_buffer(raw)
	if err != OK or img.is_empty() or img.get_width()*img.get_height()>16777216:
		return null
	img.generate_mipmaps()
	return img

func _matches(raw: PackedByteArray,digest: String) -> bool:
	if raw.is_empty():
		return false
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(raw)
	return ctx.finish().hex_encode()==digest

func _verified(raw: PackedByteArray, digest: String) -> Image:
	return _image(raw) if _matches(raw,digest) else null

func catalog(key: String) -> Dictionary:
	var base: Dictionary = Catalog.read("res://assets/i18n/"+key+".csv")
	if key in Catalog.REMOTE and _active.has(key):
		var digest: String = _active[key]
		var path: String = cache_dir.path_join(digest+".csv")
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path)==digest:
			var custom: Dictionary = Catalog.read(path)
			if Catalog.compatible(base,custom):
				return custom
	return base

func _cached(digest: String) -> Image:
	var path: String = cache_dir.path_join(digest+".img")
	if FileAccess.file_exists(path):
		return _verified(FileAccess.get_file_as_bytes(path),digest)
	return null

func get_texture(asset_key: String, local_path: String = "") -> Texture2D:
	if _textures.has(asset_key):
		return _textures[asset_key]
	var img: Image
	var texture: Texture2D
	if _active.has(asset_key):
		img = _cached(_active[asset_key])
	if img == null and (local_path.begins_with("res://assets/art/") or local_path.begins_with("user://")) and not ".." in local_path:
		for ext: String in ["png","jpg","jpeg","webp"]:
			var path: String = local_path.get_basename()+"."+ext
			if ResourceLoader.exists(path,"Texture2D"):
				texture = ResourceLoader.load(path,"Texture2D") as Texture2D
				if texture:
					break
			if FileAccess.file_exists(path):
				img = _image(FileAccess.get_file_as_bytes(path))
				if img:
					break
	if texture == null:
		if img == null:
			img = Image.create(128,128,false,Image.FORMAT_RGB8)
			img.fill(Color("265052"))
			texture = ImageTexture.create_from_image(img)
			texture.set_meta("placeholder",true)
		else:
			texture = ImageTexture.create_from_image(img)
	_textures[asset_key] = texture
	return texture

func _allowed(url: String) -> bool:
	var host: String = url.get_slice("/",2).get_slice(":",0)
	return url.begins_with("https://") or (url.begins_with("http://") and host in ["localhost","127.0.0.1"] and not "@" in url)

func _fetch(url: String, limit: int) -> PackedByteArray:
	if not _allowed(url):
		return PackedByteArray()
	var http: HTTPRequest = HTTPRequest.new()
	http.body_size_limit = limit
	http.timeout = 15
	http.max_redirects = 0
	add_child(http)
	if http.request(url) != OK:
		http.queue_free()
		return PackedByteArray()
	var reply: Array = await http.request_completed
	http.queue_free()
	return reply[3] if reply[0]==HTTPRequest.RESULT_SUCCESS and reply[1]==200 else PackedByteArray()

func _write(name: String, data: PackedByteArray) -> bool:
	var dest: String = cache_dir.path_join(name)
	var tmp: String = dest+".part"
	var stream: FileAccess = FileAccess.open(tmp,FileAccess.WRITE)
	if not stream:
		return false
	var ok: bool = stream.store_buffer(data)
	stream.close()
	return ok and DirAccess.rename_absolute(tmp,dest)==OK

func refresh(url: String = "") -> bool:
	if busy:
		return false
	busy = true
	var source: String = manifest_url if url.is_empty() else url
	var doc: Dictionary = _json(await _fetch(source,1048576))
	var success: bool = await _install(doc,source)
	busy = false
	refresh_finished.emit(success)
	return success

# Publish a generation only after every referenced file passes integrity and decode checks.
func _install(doc: Dictionary, source: String) -> bool:
	if typeof(doc.get("version")) not in [TYPE_INT,TYPE_FLOAT] or not doc.get("overrides") is Dictionary:
		return false
	var revision: int = int(doc.version)
	if revision < 0 or revision != doc.version or revision < version:
		return false
	if DirAccess.make_dir_recursive_absolute(cache_dir) != OK:
		return false
	var next: Dictionary = {}
	var changed: Array[String] = []
	for key: String in doc.overrides:
		var row: Variant = doc.overrides[key]
		if not row is Dictionary or not _digest_ok(row.get("sha256")) or not row.get("url") is String:
			return false
		var digest: String = row.sha256.to_lower()
		next[key] = digest
		var csv: bool = key in Catalog.REMOTE
		var filename: String = digest+(".csv" if csv else ".img")
		var path: String = cache_dir.path_join(filename)
		var downloaded: bool = false
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=digest:
			var url: String = row.url
			if not "://" in url:
				url = source.get_slice("?",0).get_base_dir().path_join(url)
			var bytes: PackedByteArray = await _fetch(url,LIMIT)
			if not _matches(bytes,digest) or (not csv and _image(bytes)==null) or not _write(filename,bytes):
				return false
			downloaded = true
		elif not csv and _active.get(key)!=digest and _cached(digest)==null:
			return false
		if csv and not Catalog.compatible(Catalog.read("res://assets/i18n/"+key+".csv"),Catalog.read(path)):
			return false
		if downloaded or _active.get(key)!=digest:
			changed.append(key)
	for key: String in _active:
		if not next.has(key):
			changed.append(key)
	if next == _active and version == revision and changed.is_empty():
		return true
	if not _write("index.json",JSON.stringify({"version":revision,"overrides":next}).to_utf8_buffer()):
		return false
	_active = next
	version = revision
	for key: String in changed:
		_textures.erase(key)
	for key: String in changed:
		asset_updated.emit(key)
	return true
