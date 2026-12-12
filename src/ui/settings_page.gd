class_name SettingsPage
extends RefCounted
## The settings page (E16), from the main menu and the pause menu: volumes and the
## window. Changes apply at once and are written when the page is left.

static func make(stack: MenuStack, settings: GameSettings) -> MenuPage:
	var page: MenuPage = MenuPage.new("Settings")
	page.add_slider("Volume", settings.volumes[&"Master"], func(v: float) -> void: settings.set_volume(&"Master", v))
	page.add_slider("Effects", settings.volumes[&"SFX"], func(v: float) -> void: settings.set_volume(&"SFX", v))
	page.add_slider("Menus", settings.volumes[&"UI"], func(v: float) -> void: settings.set_volume(&"UI", v))
	page.add_toggle("Full screen", settings.fullscreen, func(on: bool) -> void: settings.set_fullscreen(on))
	page.add_button("Back", func() -> void: _leave(stack, settings))
	page.on_cancel = func() -> void: _leave(stack, settings)
	return page


static func _leave(stack: MenuStack, settings: GameSettings) -> void:
	var error: Error = settings.save()
	if error != OK:
		push_warning("Settings: couldn't save (%s)" % error_string(error))
	stack.pop()
