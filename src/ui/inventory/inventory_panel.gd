class_name InventoryPanel
extends Control
## One local player's inventory, Gear and Character pages (E11, Q32), filling half the
## screen. It is driven by its player's own input (PlayerInput), not by Godot's single
## UI focus, so two local players can each have one open at once.
##
## - **Inventory:** a scrolling grid of item tiles in sections (Weapons, Armor,
##   Consumables, Crafting, Misc), with no capacity limit. Selecting gear compares it
##   with what's worn: the inventory item on the left, the equipped one on the right
##   and the changes between them. For a light weapon, a button switches the hand it
##   would go in, and the comparison follows. Other items show their info pane.
##   Each section sorts by rarity, gold value, damage per hit, DPS, level or name, or
##   by any stat (a collapsible "Stats" submenu).
## - **Gear:** the body outline with a tile per slot; the selected slot's name and its
##   gear's info pane.
## - **Character:** level and stats, the attribute and skills screens, dropping gold.
##
## Equipping, unequipping and applying affixes work only in safe areas (Q32); the
## inventory opens anywhere, to look, compare and sort. Every change is a command to
## the host (SessionItems); the panel redraws when the character's new revision
## arrives.
##
## Buttons: L1 / R1 change page, A uses (equip, unequip, apply), X drops, Y sorts, R2
## switches a weapon's hand, B or Start closes. Keyboard: Shift / Q, E, 1, 2, left
## mouse, M or Tab; WASD or the D-pad keys move.

## The player closed it.
signal close_requested
## The player asked for the attribute and skills screens.
signal character_menu_requested

enum Page { INVENTORY, GEAR, CHARACTER }

const PAGE_NAMES: PackedStringArray = ["Inventory", "Gear", "Character"]
const COLUMNS: int = 5
const TILE: float = 50.0
const FONT_SIZE: int = 15
const REPEAT_DELAY: float = 0.35
const REPEAT_EVERY: float = 0.1
const NAV_ACTIONS: Dictionary[StringName, Vector2i] = {
	GameActions.DPAD_UP: Vector2i.UP, GameActions.DPAD_DOWN: Vector2i.DOWN,
	GameActions.DPAD_LEFT: Vector2i.LEFT, GameActions.DPAD_RIGHT: Vector2i.RIGHT,
	GameActions.MOVE_UP: Vector2i.UP, GameActions.MOVE_DOWN: Vector2i.DOWN,
	GameActions.MOVE_LEFT: Vector2i.LEFT, GameActions.MOVE_RIGHT: Vector2i.RIGHT,
}
const SORTS: PackedStringArray = ["picked up", "rarity", "gold value", "damage per hit", "DPS", "level", "name"]

var session: GameSession
var slot: int = 0
var player: PlayerInput = null
var catalog: ItemCatalog = null
var page: Page = Page.INVENTORY
## Inventory page: the selected item, by seed (kept across redraws), and the hand a
## light weapon would go in.
var selected_seed: int = -1
var offhand: bool = false
## Gear page: the selected slot.
var selected_slot: StringName = &"helmet"
## Character page: the selected option, and how much gold to drop.
var character_option: int = 0
var gold_to_drop: int = 10
## Section -> its sort ("rarity", "stat:melee_damage", ...).
var sorts: Dictionary[String, String] = {}

var _tabs: Label
var _gold: Label
var _title: Label
var _body: Control
var _hints: Label
var _note: Label
var _note_left: float = 0.0
## Inventory page: tiles in order, and their rows for moving up and down.
var _tiles: Array[ItemIcon] = []
var _rows: Array[Array] = []
var _scroll: ScrollContainer
var _outline: GearOutline
## An open list (sorting, affix targets, confirming): [text, enabled, Callable] rows.
var _list: Array[Array] = []
var _list_index: int = 0
var _list_title: String = ""
var _list_box: PanelContainer
var _stats_open: bool = false
var _held: StringName = &""
var _held_for: float = 0.0


func _init() -> void:
	theme = MenuTheme.get_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background: ColorRect = ColorRect.new()
	background.color = Color(0.04, 0.05, 0.06, 0.97)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)


## Starts showing the player in `player_slot`'s items, read from `game_session`.
func setup(game_session: GameSession, player_slot: int, input: PlayerInput) -> void:
	session = game_session
	slot = player_slot
	player = input
	if catalog == null:
		catalog = ItemCatalog.shared()
	if player != null:
		player.action_pressed.connect(_on_pressed)
		player.action_released.connect(_on_released)
	# Methods, not lambdas: Godot drops these connections when the panel is freed.
	session.character_changed.connect(_on_character_changed)
	session.items.gear_changed.connect(_on_gear_changed)
	_build()
	refresh()


func _on_character_changed(changed_slot: int, _character: CharacterSave) -> void:
	if changed_slot == slot:
		refresh()


func _on_gear_changed(changed: PlayerFighter) -> void:
	if changed == session.local_player(slot):
		refresh()


func character() -> CharacterSave:
	return session.local_character(slot)


func fighter() -> PlayerFighter:
	return session.local_player(slot)


## Whether gear can change where the player stands (Q32): the host checks again.
func in_safe_area() -> bool:
	var map: RegionMap = session.world.terrain if session.world != null else null
	var me: PlayerFighter = fighter()
	return map == null or me == null or map.is_safe(me.global_position)


func _build() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	margin.add_child(column)
	var top: HBoxContainer = HBoxContainer.new()
	column.add_child(top)
	_title = _label(top, 18)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gold = _label(top, FONT_SIZE, Color(1.0, 0.82, 0.35))
	_tabs = _label(column, FONT_SIZE)
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.clip_contents = true
	column.add_child(_body)
	_note = _label(column, FONT_SIZE, MenuTheme.FOCUS)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hints = _label(column, 13, MenuTheme.DIM)
	_hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list_box = PanelContainer.new()
	_list_box.visible = false
	_list_box.z_index = 5
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.1, 0.11, 0.13, 0.98)
	box.border_color = MenuTheme.FOCUS
	box.set_border_width_all(2)
	box.set_content_margin_all(14.0)
	_list_box.add_theme_stylebox_override(&"panel", box)
	add_child(_list_box)


## Redraws the current page from the character's newest revision.
func refresh() -> void:
	var mine: CharacterSave = character()
	var me: PlayerFighter = fighter()
	if mine == null or me == null:
		return
	_title.text = "%s  ·  %s %d" % [mine.name, me.class_def.display_name, me.level]
	_gold.text = "%d gold" % mine.gold
	var tabs: PackedStringArray = PackedStringArray()
	for i: int in PAGE_NAMES.size():
		tabs.append("[ %s ]" % PAGE_NAMES[i] if i == page else PAGE_NAMES[i])
	_tabs.text = "   ".join(tabs) + "      (%s)" % _key("L1 / R1", "Shift / Q")
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_tiles.clear()
	_rows.clear()
	_outline = null
	match page:
		Page.INVENTORY:
			_build_inventory(mine, me)
		Page.GEAR:
			_build_gear(mine, me)
		Page.CHARACTER:
			_build_character(mine, me)
	_show_list()


# --- Inventory page --------------------------------------------------------------------------

## The carried items of `section`, sorted as that section asks.
func section_items(section: String) -> Array[Item]:
	var out: Array[Item] = []
	var mine: CharacterSave = character()
	if mine == null:
		return out
	for item: Item in mine.inventory:
		var def: ItemDef = item.def(catalog)
		if (def.section() if def != null else ItemDef.SECTIONS[4]) == section:
			out.append(item)
	var key: String = sorts.get(section, SORTS[0])
	if key == SORTS[0]:
		return out
	var values: Dictionary[int, Variant] = {}
	for item: Item in out:
		values[item.seed_value] = _sort_value(item, key)
	out.sort_custom(func(a: Item, b: Item) -> bool:
		var va: Variant = values[a.seed_value]
		var vb: Variant = values[b.seed_value]
		if va == vb:
			return a.seed_value < b.seed_value
		return va < vb if key == "name" else va > vb)
	return out


func _sort_value(item: Item, key: String) -> Variant:
	var def: ItemDef = item.def(catalog)
	if def == null:
		return "" if key == "name" else -INF
	match key:
		"rarity":
			return float(catalog.rarity_rank(def.rarity))
		"gold value":
			return float(def.gold_value)
		"damage per hit":
			return def.damage
		"DPS":
			return def.dps()
		"level":
			return float(def.level)
		"name":
			return def.display_name
	var stat: StringName = StringName(key.trim_prefix("stat:"))
	var total: float = def.effects.get(stat, 0.0) + item.affix_effects(catalog).get(stat, 0.0)
	if stat == Stat.BASE_THREAT:
		total += def.threat
	return total


func selected_item() -> Item:
	var mine: CharacterSave = character()
	return mine.inventory_item(selected_seed) if mine != null else null


func _build_inventory(mine: CharacterSave, me: PlayerFighter) -> void:
	var split: VBoxContainer = VBoxContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.add_child(split)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_stretch_ratio = 0.9
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(_scroll)
	var sections: VBoxContainer = VBoxContainer.new()
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(sections)
	var first: Item = null
	var found: bool = false
	for section: String in ItemDef.SECTIONS:
		var items: Array[Item] = section_items(section)
		var sort: String = sorts.get(section, SORTS[0])
		_label(sections, 14, MenuTheme.DIM).text = "%s  (%d)%s" % [section, items.size(), "  · by %s" % sort.trim_prefix("stat:").replace("_", " ") if sort != SORTS[0] else ""]
		if items.is_empty():
			_label(sections, 13, Color(MenuTheme.DIM, 0.6)).text = "  nothing yet" if section != "Consumables" else "  potions come with the class for now"
			continue
		var grid: GridContainer = GridContainer.new()
		grid.columns = COLUMNS
		sections.add_child(grid)
		for i: int in items.size():
			var tile: ItemIcon = ItemIcon.new(TILE)
			tile.catalog = catalog
			tile.set_item(items[i])
			grid.add_child(tile)
			if i % COLUMNS == 0:
				_rows.append([])
			_rows.back().append(_tiles.size())
			_tiles.append(tile)
			first = items[i] if first == null else first
			found = found or items[i].seed_value == selected_seed
	if not found:
		selected_seed = first.seed_value if first != null else -1
	for tile: ItemIcon in _tiles:
		tile.selected = tile.item.seed_value == selected_seed
	_reveal_selected.call_deferred()
	var detail: Control = _inventory_detail(mine, me)
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(detail)
	var item: Item = selected_item()
	var def: ItemDef = item.def(catalog) if item != null else null
	var verbs: PackedStringArray = PackedStringArray()
	if def != null and def.is_gear():
		verbs.append("%s equip" % _key("A", "E"))
		if catalog.hand_of(def) == "light":
			verbs.append("%s other hand" % _key("R2", "left click"))
	elif def != null and def.kind == ItemDef.AFFIX:
		verbs.append("%s apply" % _key("A", "E"))
	if item != null:
		verbs.append("%s drop" % _key("X", "1"))
	verbs.append("%s sort" % _key("Y", "2"))
	verbs.append("%s close" % _key("B", "M"))
	_hints.text = "  ".join(verbs)


## Scrolls the selected tile into view, once the grid has its layout.
func _reveal_selected() -> void:
	if page != Page.INVENTORY or _scroll == null or not is_instance_valid(_scroll):
		return
	for tile: ItemIcon in _tiles:
		if tile.selected and is_instance_valid(tile) and _scroll.is_ancestor_of(tile):
			_scroll.ensure_control_visible(tile)


func _inventory_detail(mine: CharacterSave, me: PlayerFighter) -> Control:
	var item: Item = selected_item()
	var def: ItemDef = item.def(catalog) if item != null else null
	var sheet: StatSheet = GearStats.compute(me.attribute_totals(), mine.equipment, catalog, StatTable.shared()).sheet
	if def == null or not def.is_gear():
		var pane: VBoxContainer = VBoxContainer.new()
		if item == null:
			_label(pane, FONT_SIZE, MenuTheme.DIM).text = "Nothing carried. Drops from enemies are yours alone; pick them up with Interact."
		else:
			_item_pane(pane, item, sheet, "")
		return pane
	var gear_slot: StringName = Equipment.slot_for(def, catalog, offhand)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	var left: VBoxContainer = _column(row)
	var middle: VBoxContainer = _column(row)
	var right: VBoxContainer = _column(row)
	_item_pane(left, item, sheet, "Inventory")
	var worn: Item = mine.equipment.item_in(gear_slot)
	_label(right, 13, MenuTheme.DIM).text = "Equipped (%s)" % ItemText.slot_name(gear_slot).to_lower()
	if worn != null:
		_item_pane(right, worn, sheet, "")
	else:
		_label(right, 14, MenuTheme.DIM).text = "Nothing"
	_label(middle, 13, MenuTheme.DIM).text = "Equipping it"
	var refusal: String = mine.equipment.equip_refusal(item, gear_slot, catalog, mine.level)
	if not refusal.is_empty():
		_label(middle, 14, Color(1.0, 0.5, 0.45)).text = refusal
		return row
	var after: Equipment = mine.equipment.copy()
	var returned: Array[Item] = after.equip(item.copy(), gear_slot, catalog)
	var lines: PackedStringArray = ItemText.change_lines(me.attribute_totals(), mine.equipment, after, me.class_def, mine.level, catalog)
	if lines.is_empty():
		lines.append("No change")
	for line: String in lines:
		var label: Label = _label(middle, 14, Color(0.55, 0.9, 0.5) if line.begins_with("+") else (Color(1.0, 0.5, 0.45) if line.begins_with("-") else MenuTheme.TEXT))
		label.text = line
	for back: Item in returned:
		if worn == null or not back.same_as(worn):
			_label(middle, 13, MenuTheme.DIM).text = "Returns %s" % back.display_name(catalog)
	if not in_safe_area():
		_label(middle, 13, MenuTheme.FOCUS).text = "Only in a town or checkpoint room"
	return row


func _item_pane(parent: Container, item: Item, sheet: StatSheet, heading: String) -> void:
	if not heading.is_empty():
		_label(parent, 13, MenuTheme.DIM).text = heading
	var name_label: Label = _label(parent, 16, ItemText.title_color(item, catalog), true)
	name_label.text = item.display_name(catalog)
	for line: String in ItemText.info_lines(item, sheet, catalog):
		var label: Label = _label(parent, 13, MenuTheme.DIM if line.begins_with("\"") else MenuTheme.TEXT, true)
		label.text = line


# --- Gear page ---------------------------------------------------------------------------

func _build_gear(mine: CharacterSave, me: PlayerFighter) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.add_child(row)
	_outline = GearOutline.new()
	_outline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outline.size_flags_stretch_ratio = 1.1
	row.add_child(_outline)
	_outline.build(catalog.slots, TILE)
	for gear_slot: StringName in _outline.tiles:
		var tile: ItemIcon = _outline.tiles[gear_slot]
		tile.catalog = catalog
		tile.set_item(mine.equipment.item_in(gear_slot))
		tile.selected = gear_slot == selected_slot
	var info: VBoxContainer = _column(row)
	_label(info, 18).text = ItemText.slot_name(selected_slot)
	var worn: Item = mine.equipment.item_in(selected_slot)
	var sheet: StatSheet = GearStats.compute(me.attribute_totals(), mine.equipment, catalog, StatTable.shared()).sheet
	if worn != null:
		_item_pane(info, worn, sheet, "")
	else:
		_label(info, 14, MenuTheme.DIM).text = "Empty"
	_hints.text = "  ".join(PackedStringArray([
		"%s unequip" % _key("A", "E") if worn != null else "",
		"%s close" % _key("B", "M"),
	])).strip_edges()


# --- Character page ----------------------------------------------------------------------

func character_options() -> PackedStringArray:
	var mine: CharacterSave = character()
	var unspent: int = ProgressionTable.shared().unspent_attribute_points(fighter().level, fighter().attribute_points)
	return PackedStringArray([
		"Attributes and skills" + ("  (%d points to spend)" % unspent if unspent > 0 else ""),
		"Drop %d gold  (left / right: amount)" % mini(gold_to_drop, mine.gold) if mine.gold > 0 else "No gold to drop",
	])


func _build_character(mine: CharacterSave, me: PlayerFighter) -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.add_child(column)
	var options: PackedStringArray = character_options()
	character_option = clampi(character_option, 0, options.size() - 1)
	for i: int in options.size():
		var label: Label = _label(column, 16, MenuTheme.FOCUS if i == character_option else MenuTheme.TEXT)
		label.text = ("> " if i == character_option else "   ") + options[i]
	var table: ProgressionTable = ProgressionTable.shared()
	var lines: PackedStringArray = PackedStringArray([
		"",
		"Level %d  ·  XP %d / %d" % [me.level, me.xp, table.xp_to_next(me.level)],
		"HP %d  ·  MP %d  ·  move speed %s m/s" % [roundi(me.max_hp), roundi(me.max_mp), str(snappedf(me.move_speed, 0.1))],
		"Damage reduction %s%%" % str(snappedf((1.0 - DamageRules.reduce(1.0, me.armour, [])) * 100.0, 0.1)),
	])
	var totals: Dictionary[StringName, int] = me.attribute_totals()
	var names: PackedStringArray = PackedStringArray()
	for attribute: StringName in Stat.ATTRIBUTES:
		names.append("%s %d" % [String(attribute).to_upper(), totals[attribute]])
	lines.append("  ".join(names))
	for stat: StringName in Stat.STATS:
		if absf(me.stats.bonus(stat)) > 0.0005:
			lines.append(ItemText.effect_line(stat, me.stats.bonus(stat)))
	for line: String in lines:
		_label(column, 13).text = line
	_hints.text = "%s choose  %s close" % [_key("A", "E"), _key("B", "M")]


# --- Input --------------------------------------------------------------------------------

func _on_pressed(action: StringName) -> void:
	if not is_visible_in_tree():
		return
	if NAV_ACTIONS.has(action):
		_held = action
		_held_for = 0.0
	handle(action)


func _on_released(action: StringName) -> void:
	if action == _held:
		_held = &""


func _process(delta: float) -> void:
	_note_left -= delta
	if _note_left <= 0.0:
		_note.text = ""
	if _held == &"":
		return
	if player == null or not player.is_pressed(_held):
		_held = &""
		return
	var before: float = _held_for
	_held_for += delta
	if _held_for >= REPEAT_DELAY and floorf((_held_for - REPEAT_DELAY) / REPEAT_EVERY) != floorf((before - REPEAT_DELAY) / REPEAT_EVERY):
		handle(_held)


## One press of `action` (a GameActions name). Tests call it directly.
func handle(action: StringName) -> void:
	if not _list.is_empty():
		_list_input(action)
		return
	match action:
		GameActions.MENU, GameActions.FACE_EAST:
			close_requested.emit()
			return
		GameActions.MODIFIER:
			_change_page(-1)
			return
		GameActions.SWAP_WEAPON:
			_change_page(1)
			return
	if NAV_ACTIONS.has(action):
		_move(NAV_ACTIONS[action])
		return
	match page:
		Page.INVENTORY:
			_inventory_input(action)
		Page.GEAR:
			if action == GameActions.FACE_SOUTH and character().equipment.item_in(selected_slot) != null:
				if _gear_refused():
					return
				session.items.unequip(slot, selected_slot)
				Sfx.play("ui.press")
		Page.CHARACTER:
			if action == GameActions.FACE_SOUTH:
				_character_choose()


func _change_page(by: int) -> void:
	page = wrapi(page + by, 0, PAGE_NAMES.size()) as Page
	Sfx.play("ui.toggle")
	refresh()


func _inventory_input(action: StringName) -> void:
	var item: Item = selected_item()
	var def: ItemDef = item.def(catalog) if item != null else null
	match action:
		GameActions.FACE_NORTH:
			_open_sort()
		GameActions.FACE_WEST:
			if item != null:
				_open_list("Drop %s? Anyone can pick it up." % item.display_name(catalog), [
					["Drop it", true, func() -> void:
						session.items.drop_item(slot, item.seed_value)
						Sfx.play("ui.press")],
					["Keep it", true, func() -> void: pass],
				])
		GameActions.PRIMARY:
			if def != null and catalog.hand_of(def) == "light":
				offhand = not offhand
				Sfx.play("ui.toggle")
				refresh()
		GameActions.FACE_SOUTH:
			if def == null:
				return
			if def.is_gear():
				if _gear_refused():
					return
				var gear_slot: StringName = Equipment.slot_for(def, catalog, offhand)
				var refusal: String = character().equipment.equip_refusal(item, gear_slot, catalog, character().level)
				if not refusal.is_empty():
					show_note(refusal)
					return
				session.items.equip(slot, item.seed_value, gear_slot == ItemCatalog.OFFHAND)
				Sfx.play("ui.press")
			elif def.kind == ItemDef.AFFIX:
				_open_affix_targets(item, def)


func _gear_refused() -> bool:
	if in_safe_area():
		return false
	show_note(SessionItems.REFUSED_NOT_SAFE)
	return true


func _character_choose() -> void:
	match character_option:
		0:
			character_menu_requested.emit()
		1:
			var amount: int = mini(gold_to_drop, character().gold)
			if amount > 0:
				_open_list("Drop %d gold? Anyone can pick it up." % amount, [
					["Drop it", true, func() -> void: session.items.drop_gold(slot, amount)],
					["Keep it", true, func() -> void: pass],
				])


func _move(step: Vector2i) -> void:
	match page:
		Page.INVENTORY:
			_move_in_grid(step)
		Page.GEAR:
			_move_in_outline(step)
		Page.CHARACTER:
			if step.y != 0:
				character_option = wrapi(character_option + step.y, 0, character_options().size())
			elif character_option == 1:
				gold_to_drop = clampi(gold_to_drop + step.x * (10 if gold_to_drop >= 10 else 1), 1, maxi(character().gold, 1))
			refresh()
	Sfx.play("ui.focus")


func _move_in_grid(step: Vector2i) -> void:
	var index: int = -1
	for i: int in _tiles.size():
		if _tiles[i].item.seed_value == selected_seed:
			index = i
	if index < 0:
		return
	var row: int = 0
	for r: int in _rows.size():
		if _rows[r].has(index):
			row = r
	var column: int = _rows[row].find(index)
	if step.x != 0:
		column = clampi(column + step.x, 0, _rows[row].size() - 1)
	else:
		row = clampi(row + step.y, 0, _rows.size() - 1)
		column = mini(column, _rows[row].size() - 1)
	selected_seed = _tiles[_rows[row][column]].item.seed_value
	offhand = false
	refresh()


func _move_in_outline(step: Vector2i) -> void:
	if _outline == null:
		return
	var from: Vector2 = GearOutline.PLACES.get(selected_slot, Vector2(0.5, 0.5))
	var direction: Vector2 = Vector2(step)
	var best: StringName = selected_slot
	var best_score: float = INF
	for gear_slot: StringName in _outline.tiles:
		var offset: Vector2 = GearOutline.PLACES.get(gear_slot, Vector2(0.5, 0.5)) - from
		var along: float = offset.dot(direction)
		if gear_slot == selected_slot or along <= 0.01:
			continue
		var score: float = along + absf(offset.cross(direction)) * 2.0
		if score < best_score:
			best = gear_slot
			best_score = score
	selected_slot = best
	refresh()


# --- Lists (sorting, affix targets, confirming) --------------------------------------------

func _open_list(title: String, rows: Array) -> void:
	_list_title = title
	_list.assign(rows)
	_list_index = 0
	while _list_index < _list.size() - 1 and not _list[_list_index][1]:
		_list_index += 1
	_show_list()


func _close_list() -> void:
	_list.clear()
	_stats_open = false
	_show_list()


func _list_input(action: StringName) -> void:
	match action:
		GameActions.FACE_EAST, GameActions.MENU:
			_close_list()
		GameActions.FACE_SOUTH:
			var row: Array = _list[_list_index]
			if row[1]:
				var chosen: Callable = row[2]
				_close_list()
				chosen.call()
		_:
			if NAV_ACTIONS.has(action) and NAV_ACTIONS[action].y != 0:
				_list_index = wrapi(_list_index + NAV_ACTIONS[action].y, 0, _list.size())
				Sfx.play("ui.focus")
				_show_list()


func _show_list() -> void:
	for child: Node in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	_list_box.visible = not _list.is_empty()
	if _list.is_empty():
		return
	var column: VBoxContainer = VBoxContainer.new()
	_list_box.add_child(column)
	_label(column, 16).text = _list_title
	for i: int in _list.size():
		var row: Array = _list[i]
		var color: Color = MenuTheme.FOCUS if i == _list_index else (MenuTheme.TEXT if row[1] else Color(MenuTheme.DIM, 0.6))
		_label(column, 14, color).text = ("> " if i == _list_index else "   ") + str(row[0])
	_list_box.reset_size()
	_list_box.size.x = minf(_list_box.get_combined_minimum_size().x, size.x - 40.0)
	_list_box.position = ((size - _list_box.get_combined_minimum_size()) * 0.5).max(Vector2(20.0, 20.0))


## Is a list (sort menu, targets, confirmation) open?
func list_open() -> bool:
	return not _list.is_empty()


func list_rows() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for row: Array in _list:
		out.append(str(row[0]))
	return out


func _current_section() -> String:
	var def: ItemDef = selected_item().def(catalog) if selected_item() != null else null
	return def.section() if def != null else ItemDef.SECTIONS[0]


func _open_sort() -> void:
	var section: String = _current_section()
	var rows: Array = []
	for key: String in SORTS:
		rows.append([key.capitalize() if key != "DPS" else key, true, _set_sort.bind(section, key)])
	rows.append(["Stats  %s" % ("v" if _stats_open else ">"), true, func() -> void:
		_stats_open = not _stats_open
		_open_sort()])
	if _stats_open:
		for stat: StringName in Stat.ATTRIBUTES + Stat.STATS:
			var label: String = StatTable.shared().names.get(stat, "") if Stat.ATTRIBUTES.has(stat) else ItemText.stat_label(stat)
			rows.append(["    " + label, true, _set_sort.bind(section, "stat:" + String(stat))])
	var keep_stats: bool = _stats_open
	_open_list("Sort %s by" % section, rows)
	_stats_open = keep_stats


func _set_sort(section: String, key: String) -> void:
	sorts[section] = key
	refresh()


func _open_affix_targets(affix_item: Item, affix: ItemDef) -> void:
	var rows: Array = []
	var mine: CharacterSave = character()
	var targets: Array[Item] = mine.equipment.items(catalog)
	for item: Item in mine.inventory:
		var def: ItemDef = item.def(catalog)
		if def != null and def.is_gear():
			targets.append(item)
	for target: Item in targets:
		var refusal: String = target.affix_refusal(affix, catalog)
		var worn: bool = mine.equipment.find(target.seed_value) != &""
		var text: String = "%s%s" % [target.display_name(catalog), "  (worn)" if worn else ""]
		if not refusal.is_empty():
			text += "  - " + refusal
		var target_seed: int = target.seed_value
		rows.append([text, refusal.is_empty(), func() -> void:
			if _gear_refused():
				return
			session.items.apply_affix(slot, affix_item.seed_value, target_seed)
			Sfx.play("ui.press")])
	if rows.is_empty():
		show_note("No gear to apply %s to" % affix.display_name)
		return
	_open_list("Apply %s to" % affix.display_name, rows)


func show_note(text: String) -> void:
	_note.text = text
	_note_left = 3.0


# --- Helpers ------------------------------------------------------------------------------

## The pad's name for a button, or the keyboard's.
func _key(pad: String, keys: String) -> String:
	return keys if player != null and player.is_keyboard_mouse() else pad


func _label(parent: Node, font_size: int, color: Color = MenuTheme.TEXT, wrap: bool = false) -> Label:
	var label: Label = Label.new()
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _column(parent: Container) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	return column
