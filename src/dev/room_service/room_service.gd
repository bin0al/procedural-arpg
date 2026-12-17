class_name RoomService
extends Node
## Runs the room validator and 3D preview for the room editor (E18a, E18b,
## docs/systems/room-editor.md). The editor's validator page starts the web build on this
## scene; the page passes each request to godotRoomCheck() and this answers through
## godotRoomReply(), so the editor always shows the game's own verdict (Q18). While the
## editor's preview is open, requests carry "preview": true and each valid room is built
## in 3D (RoomPreview) in the same page, which the editor shows.
##
## Request (JSON text): {"id", "set", "name", "png" (base64), "height" (base64, optional),
## "sidecar" (text), "tile_sets": [{"file", "text"}], "preview" (optional)}. Without tile
## sets it uses the ones in the build.
## Reply: {"type": "result", "id", "errors": [...]}, or once at start {"type": "ready",
## "enemies": [{"id", "name"}]}, the enemies a spawn group can name.
##
## Started with the user argument FLAG: the main scene switches here when it sees it.

const FLAG: String = "--room-service"
const SCENE: String = "res://src/dev/room_service/room_service.tscn"

var _callback: JavaScriptObject
var _preview: RoomPreview


func _ready() -> void:
	if not OS.has_feature("web"):
		print("RoomService only runs in the web build (for the room editor).")
		get_tree().quit()
		return
	# Redraw only when something changes: the page sits idle behind the editor.
	OS.low_processor_usage_mode = true
	_preview = RoomPreview.new()
	_preview.name = "Preview"
	add_child(_preview)
	_callback = JavaScriptBridge.create_callback(_on_request)
	JavaScriptBridge.get_interface("window").set("godotRoomCheck", _callback)
	_reply({"type": "ready", "enemies": enemy_list()})


## Every enemy in the build, for the editor's spawn group menus: [{"id", "name"}].
static func enemy_list() -> Array[Dictionary]:
	var enemies: Array[Dictionary] = []
	for enemy_id: String in EnemyDef.all_ids():
		var enemy: EnemyDef = EnemyDef.load_id(enemy_id)
		enemies.append({"id": enemy_id, "name": enemy.display_name if enemy != null else enemy_id})
	return enemies


## Validates one request; pure apart from the reply, so tests call it directly.
static func check(request: Dictionary) -> Dictionary:
	return reply_for(request, load_room(request))


static func reply_for(request: Dictionary, loaded: Array) -> Dictionary:
	var tiles: TileRegistry = loaded[0]
	var result: RoomLoader.Result = loaded[1]
	var errors: PackedStringArray = tiles.errors.duplicate()
	errors.append_array(result.errors)
	return {"type": "result", "id": request.get("id"), "errors": Array(errors)}


## [the tile registry, the RoomLoader result] for a request.
static func load_room(request: Dictionary) -> Array:
	var tiles: TileRegistry
	var tile_sets: Variant = request.get("tile_sets", [])
	if tile_sets is Array and not (tile_sets as Array).is_empty():
		tiles = TileRegistry.new()
		for entry: Variant in tile_sets:
			if entry is Dictionary:
				tiles.add_set(str(entry.get("text", "")), str(entry.get("file", "")))
	else:
		tiles = TileRegistry.load_dir()
	var png: PackedByteArray = Marshalls.base64_to_raw(str(request.get("png", "")))
	var height: PackedByteArray = Marshalls.base64_to_raw(str(request.get("height", ""))) if request.get("height", "") != "" else PackedByteArray()
	var result: RoomLoader.Result = RoomLoader.parse(str(request.get("name", "")), str(request.get("set", "")), png, str(request.get("sidecar", "")), tiles, height)
	return [tiles, result]


func _on_request(args: Array) -> void:
	var request: Variant = JSON.parse_string(str(args[0])) if not args.is_empty() else null
	if request is Dictionary:
		var loaded: Array = load_room(request)
		_reply(reply_for(request, loaded))
		if request.get("preview", false):
			_show(loaded)
	else:
		_reply({"type": "result", "id": null, "errors": ["The editor sent a request the validator couldn't read."]})


func _show(loaded: Array) -> void:
	var tiles: TileRegistry = loaded[0]
	var result: RoomLoader.Result = loaded[1]
	if result.room != null and tiles.errors.is_empty():
		_preview.show_room(result.room, tiles)
	else:
		_preview.set_status("Not updated: the room has problems (see the editor).")


func _reply(message: Dictionary) -> void:
	JavaScriptBridge.eval("window.godotRoomReply(%s)" % JSON.stringify(JSON.stringify(message)), true)
