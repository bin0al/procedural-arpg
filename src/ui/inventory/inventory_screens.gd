class_name InventoryScreens
extends CanvasLayer
## The inventory halves of the screen (Q32). The first local player to open their
## inventory gets the left half and a full-height preview of their character on the
## right; a second player who opens theirs takes over the right half, so each has half
## the screen. While both halves are in use nobody else can open theirs. The halves
## cover the whole screen, split or not.
##
## Each panel is driven by its own player's input (InventoryPanel), so both halves work
## at once; the game decides what opening one pauses (Q34).

## The player in `slot` closed theirs.
signal closed(slot: int)
## The player in `slot` asked for the attribute and skills screens.
signal character_menu_requested(slot: int)

const REFUSED_FULL: String = "Two inventories are open: wait for one to close"

var session: GameSession
## Slot -> its open panel.
var panels: Dictionary[int, InventoryPanel] = {}
var _preview: CharacterPreview = null


func _init() -> void:
	name = "Inventory"
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS


func any_open() -> bool:
	return not panels.is_empty()


func is_open_for(slot: int) -> bool:
	return panels.has(slot)


## Why the player in `slot` can't open theirs now, or "".
func open_refusal(slot: int) -> String:
	if panels.has(slot) or panels.size() < 2:
		return ""
	return REFUSED_FULL


## Opens the inventory of the player in `slot`, driven by `input`. False when both
## halves are taken.
func open(slot: int, input: PlayerInput) -> bool:
	if panels.has(slot):
		return true
	if not open_refusal(slot).is_empty() or session == null or session.local_player(slot) == null:
		return false
	var panel: InventoryPanel = InventoryPanel.new()
	panel.name = "Panel%d" % slot
	add_child(panel)
	panel.setup(session, slot, input)
	panel.close_requested.connect(close.bind(slot))
	panel.character_menu_requested.connect(func() -> void: character_menu_requested.emit(slot))
	panels[slot] = panel
	_layout()
	Sfx.play("ui.toggle")
	return true


func close(slot: int) -> void:
	var panel: InventoryPanel = panels.get(slot)
	if panel == null:
		return
	panels.erase(slot)
	remove_child(panel)
	panel.queue_free()
	_layout()
	Sfx.play("ui.toggle")
	closed.emit(slot)


func close_all() -> void:
	for slot: int in panels.keys():
		close(slot)


## Left half for the first, right half for the second; one alone shares the screen
## with its player's preview.
func _layout() -> void:
	var slots: Array[int] = panels.keys()
	for i: int in slots.size():
		var panel: InventoryPanel = panels[slots[i]]
		panel.anchor_left = 0.5 * i
		panel.anchor_right = 0.5 * (i + 1)
		panel.anchor_top = 0.0
		panel.anchor_bottom = 1.0
		panel.offset_left = 0.0
		panel.offset_right = 0.0
		panel.offset_top = 0.0
		panel.offset_bottom = 0.0
	var want_preview: bool = slots.size() == 1
	if want_preview and _preview == null:
		_preview = CharacterPreview.new()
		add_child(_preview)
		_preview.anchor_left = 0.5
		_preview.anchor_right = 1.0
		_preview.anchor_bottom = 1.0
	elif not want_preview and _preview != null:
		remove_child(_preview)
		_preview.queue_free()
		_preview = null
	if _preview != null:
		_preview.follow(session.local_player(slots[0]))


## The preview beside a lone panel (or null): tests look at it.
func preview() -> CharacterPreview:
	return _preview
