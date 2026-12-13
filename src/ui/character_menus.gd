class_name CharacterMenus
extends RefCounted
## The character menu a player opens with Start (Tab) in game (E17, Q40; ui.md,
## Levelling up). After Champions of Norrath: with unspent attribute points it opens on
## the attribute screen, and confirming there leads on to the skills screen. Without
## any, it opens on a summary that reaches both. Leaving the attribute screen keeps the
## points banked, and points can be spent anywhere (Travis, 2026-12-13). The inventory
## joins this menu with E11.
##
## Spending goes through GameSession.spend_attribute_points(), so the host checks it.

## The first page for the local player in `slot`, or null if they aren't playing.
static func open_page(stack: MenuStack, session: GameSession, slot: int, on_close: Callable) -> MenuPage:
	var fighter: PlayerFighter = session.local_player(slot)
	if fighter == null:
		return null
	if ProgressionTable.shared().unspent_attribute_points(fighter.level, fighter.attribute_points) > 0:
		return attribute_page(stack, session, slot, on_close, true)
	return summary_page(stack, session, slot, on_close)


## Level, XP and points, with the attribute and skills screens.
static func summary_page(stack: MenuStack, session: GameSession, slot: int, on_close: Callable) -> MenuPage:
	var fighter: PlayerFighter = session.local_player(slot)
	var table: ProgressionTable = ProgressionTable.shared()
	var page: MenuPage = MenuPage.new(_who(fighter), "%s, level %d  ·  XP %d / %d" % [
		fighter.class_def.display_name, fighter.level, fighter.xp, table.xp_to_next(fighter.level)])
	var unspent: int = table.unspent_attribute_points(fighter.level, fighter.attribute_points)
	page.add_button("Attributes" + ("  (%d to spend)" % unspent if unspent > 0 else ""), func() -> void:
		stack.push(attribute_page(stack, session, slot, on_close, false)))
	page.add_button("Skills  (%d skill points)" % table.unspent_skill_points(fighter.level), func() -> void:
		stack.push(skills_page(session, slot, on_close)))
	page.add_button("Close", on_close)
	return page


## Each attribute's total (class spread plus points spent) and what a point gives.
## Pressing an attribute (or right) puts a point in it, left takes it back; Confirm
## spends them. `then_skills`: confirming goes on to the skills screen in its place
## (the flow after a level-up); otherwise it goes back.
static func attribute_page(stack: MenuStack, session: GameSession, slot: int, on_close: Callable, then_skills: bool) -> MenuPage:
	var fighter: PlayerFighter = session.local_player(slot)
	var stat_table: StatTable = StatTable.shared()
	var available: int = ProgressionTable.shared().unspent_attribute_points(fighter.level, fighter.attribute_points)
	var totals: Dictionary[StringName, int] = fighter.attribute_totals()
	var pending: Dictionary[StringName, int] = {}
	var page: MenuPage = MenuPage.new("Attributes")
	var values: Dictionary[StringName, Label] = {}
	# Lambdas capture locals by value: these boxes let them share what changes.
	var confirm: Array[Button] = []
	var describing: Array[StringName] = [Stat.ATTRIBUTES[0]]

	var refresh: Callable = func() -> void:
		var left: int = available - ProgressionTable.points_in(pending)
		for attribute: StringName in values:
			var added: int = pending.get(attribute, 0)
			values[attribute].text = "%s%d" % ["(+%d)  " % added if added > 0 else "", totals[attribute] + added]
		var lines: PackedStringArray = PackedStringArray()
		lines.append("%d point%s to spend" % [left, "" if left == 1 else "s"] if available > 0 else "No points to spend")
		lines.append(describe(describing[0]))
		page.set_note("\n".join(lines))
		if not confirm.is_empty():
			confirm[0].disabled = pending.is_empty()

	var change: Callable = func(attribute: StringName, by: int) -> void:
		var now: int = pending.get(attribute, 0) + by
		if now < 0 or (by > 0 and ProgressionTable.points_in(pending) >= available):
			return
		if now == 0:
			pending.erase(attribute)
		else:
			pending[attribute] = now
		refresh.call()

	for attribute: StringName in Stat.ATTRIBUTES:
		var row: Button = page.add_button(stat_table.names.get(attribute, String(attribute)), change.bind(attribute, 1))
		var value: Label = Label.new()
		value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		value.offset_right = -16.0
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(value)
		values[attribute] = value
		row.focus_entered.connect(func() -> void:
			describing[0] = attribute
			refresh.call())
		row.gui_input.connect(func(event: InputEvent) -> void:
			if event.is_action_pressed(&"ui_right"):
				change.call(attribute, 1)
				row.accept_event()
			elif event.is_action_pressed(&"ui_left"):
				change.call(attribute, -1)
				row.accept_event())
	page.add_button("Clear", func() -> void:
		pending.clear()
		refresh.call())
	confirm.append(page.add_button("Confirm", func() -> void:
		session.spend_attribute_points(slot, pending.duplicate())
		if then_skills:
			stack.replace(skills_page(session, slot, on_close))
		else:
			stack.pop()))
	refresh.call()
	return page


## Skill trees come after M1; until then skill points bank (Q40).
static func skills_page(session: GameSession, slot: int, on_close: Callable) -> MenuPage:
	var fighter: PlayerFighter = session.local_player(slot)
	var points: int = ProgressionTable.shared().unspent_skill_points(fighter.level) if fighter != null else 0
	var page: MenuPage = MenuPage.new("Skills", "Skill trees come later. Until then, skill points are banked.")
	page.add_label("%d skill point%s" % [points, "" if points == 1 else "s"])
	page.add_button("Done", on_close)
	return page


## What a point of `attribute` gives: "Might: +3% melee damage, +1% max HP, ...".
static func describe(attribute: StringName) -> String:
	var table: StatTable = StatTable.shared()
	var parts: PackedStringArray = PackedStringArray()
	var gains: Dictionary = table.per_point.get(attribute, {})
	for stat: StringName in gains:
		var amount: float = gains[stat]
		parts.append("%s%s%% %s" % ["+" if amount >= 0.0 else "", str(snappedf(amount * 100.0, 0.1)).trim_suffix(".0"), stat_label(stat)])
	return "%s: %s per point" % [table.names.get(attribute, String(attribute)), ", ".join(parts)]


## "max_hp" -> "max HP".
static func stat_label(stat: StringName) -> String:
	var words: PackedStringArray = String(stat).split("_")
	for i: int in words.size():
		if words[i] in ["hp", "mp"]:
			words[i] = words[i].to_upper()
	return " ".join(words)


static func _who(fighter: PlayerFighter) -> String:
	return fighter.player_name if not fighter.player_name.is_empty() else fighter.class_def.display_name
