class_name PlayerHudPanel
extends PanelContainer
## One local player's HUD panel in the combat prototype: HP, MP, weapon set, skills and
## items. While the player holds the modifier (L1) it shows the modified set: skills 3-6
## and the assigned items (docs/systems/ui.md). Reads state only.

const NOTICE_TIME: float = 0.7

static var _skill_buttons: PackedStringArray = PackedStringArray(["X", "Y", "A", "B"])
static var _item_directions: PackedStringArray = PackedStringArray(["Up", "Left", "Down", "Right"])

var fighter: PlayerFighter
var modifier_held: bool = false

var _title: Label
var _hp: ProgressBar
var _mp: ProgressBar
var _numbers: Label
var _weapon: Label
var _skills: Label
var _items: Label
var _status: Label
var _notice: String = ""
var _notice_left: float = 0.0


func setup(target: PlayerFighter) -> void:
	fighter = target
	custom_minimum_size = Vector2(300.0, 0.0)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	add_child(rows)
	_title = _label(rows, 16)
	_hp = _bar(rows, Color(0.75, 0.2, 0.2))
	_mp = _bar(rows, Color(0.25, 0.4, 0.9))
	_numbers = _label(rows, 12)
	_weapon = _label(rows, 13)
	_skills = _label(rows, 13)
	_items = _label(rows, 13)
	_status = _label(rows, 13)
	target.hit_taken.connect(_on_hit_taken)


func _process(delta: float) -> void:
	if fighter == null or not is_instance_valid(fighter):
		return
	_notice_left -= delta
	var def: PlayerClassDef = fighter.class_def
	_title.text = "P%d  %s%s" % [fighter.player_slot + 1, def.display_name, "   [L1 held]" if modifier_held else ""]
	_hp.max_value = fighter.max_hp
	_hp.value = fighter.hp
	_mp.max_value = fighter.max_mp
	_mp.value = fighter.mp
	_numbers.text = "HP %d / %d    MP %d / %d    Defense %d%%" % [
		ceili(fighter.hp), roundi(fighter.max_hp), floori(fighter.mp), roundi(fighter.max_mp), roundi(fighter.defense() * 100.0)]
	_weapon.text = _weapon_text()
	_skills.text = _skills_text()
	_items.text = _items_text()
	_status.text = _status_text()


func _weapon_text() -> String:
	var weapon: WeaponSet = fighter.current_weapon()
	var text: String = "Set %d/%d: %s" % [fighter.weapon_set_index + 1, fighter.class_def.weapon_sets.size(), weapon.display_name]
	if weapon.primary != null and weapon.primary.effect is ProjectileEffect and (weapon.primary.effect as ProjectileEffect).uses_load:
		text += "  (%s)" % ("loaded" if fighter.is_loaded() else "empty: L2 reloads")
	return text


func _skills_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	var first: int = 3 if modifier_held else 1
	var count: int = 4 if modifier_held else 2
	for i: int in count:
		parts.append("%s %s" % [_skill_buttons[i], _skill_name(first + i)])
	return "  ".join(parts)


func _skill_name(slot: int) -> String:
	var spec: ActionSpec = fighter.skill(slot)
	if spec == null:
		return "-"
	var text: String = spec.display_name
	if spec.mp_cost > 0.0:
		text += " (%d)" % roundi(spec.mp_cost)
	var cooldown: float = fighter.cooldown_left(spec)
	if cooldown > 0.0:
		text += " %.1fs" % cooldown
	return text


func _items_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	var first: int = 5 if modifier_held else 1
	for i: int in 4:
		var consumable: ConsumableDef = fighter.item(first + i)
		var label: String = "-"
		if consumable != null:
			label = "%s x%d" % [consumable.display_name, fighter.item_uses[first + i - 1]]
		parts.append("%s %s" % [_item_directions[i], label])
	return "  ".join(parts)


func _status_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if _notice_left > 0.0:
		parts.append(_notice)
	if fighter.dead:
		parts.append("Down, back in %.1fs" % maxf(fighter.respawn_left, 0.0))
	elif fighter.guard != null:
		parts.append("Guarding")
	elif not fighter.timeline.is_idle():
		parts.append("%s: %s" % [fighter.timeline.spec.display_name, _phase_name(fighter.timeline.phase)])
	if fighter.aim_locked:
		parts.append("Aim locked")
	for buff: Buff in fighter.buffs:
		if buff.remaining == Buff.UNTIL_SPENT:
			parts.append("%s x%d" % [buff.label, buff.poison_charges])
		else:
			parts.append("%s %.0fs" % [buff.label, ceilf(buff.remaining)])
	return "  ".join(parts)


static func _phase_name(phase: ActionTimeline.Phase) -> String:
	if phase == ActionTimeline.Phase.WIND_UP:
		return "wind-up"
	if phase == ActionTimeline.Phase.ACTIVE:
		return "active"
	if phase == ActionTimeline.Phase.HIT_STOP:
		return "hit-stop"
	if phase == ActionTimeline.Phase.RECOVERY:
		return "recovery"
	return ""


func _on_hit_taken(result: HitResult) -> void:
	if result.parried:
		_notice = "PARRY"
	elif result.blocked:
		_notice = "Blocked"
	else:
		return
	_notice_left = NOTICE_TIME


static func _label(parent: Control, size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label


static func _bar(parent: Control, color: Color) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 12.0)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	return bar
