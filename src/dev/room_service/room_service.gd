class_name RoomService
extends Node
## Runs the room validator for the room editor (E18a, docs/systems/room-editor.md). The
## editor's validator page starts the web build on this scene; the page passes each
## request to godotRoomCheck() and this answers through godotRoomReply(), so the editor
## always shows the game's own verdict (Q18).
##
## Request (JSON text): {"id", "set", "name", "png" (base64), "height" (base64, optional), "sidecar" (text),
## "tile_sets": [{"file", "text"}]}. Without tile sets it uses the ones in the build.
## Reply: {"type": "result", "id", "errors": [...]}, or {"type": "ready"} once at start.
##
## Started with the user argument FLAG: the main scene switches here when it sees it.

const FLAG: String = "--room-service"
const SCENE: String = "res://src/dev/room_service/room_service.tscn"

var _callback: JavaScriptObject


func _ready() -> void:
	if not OS.has_feature("web"):
		print("RoomService only runs in the web build (for the room editor).")
		get_tree().quit()
		return
	_callback = JavaScriptBridge.create_callback(_on_request)
	JavaScriptBridge.get_interface("window").set("godotRoomCheck", _callback)
	_reply({"type": "ready"})


## Validates one request; pure apart from the reply, so tests call it directly.
static func check(request: Dictionary) -> Dictionary:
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
	var errors: PackedStringArray = tiles.errors.duplicate()
	errors.append_array(result.errors)
	return {"type": "result", "id": request.get("id"), "errors": Array(errors)}


func _on_request(args: Array) -> void:
	var request: Variant = JSON.parse_string(str(args[0])) if not args.is_empty() else null
	if request is Dictionary:
		_reply(check(request))
	else:
		_reply({"type": "result", "id": null, "errors": ["The editor sent a request the validator couldn't read."]})


func _reply(message: Dictionary) -> void:
	JavaScriptBridge.eval("window.godotRoomReply(%s)" % JSON.stringify(JSON.stringify(message)), true)
