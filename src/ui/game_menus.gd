class_name GameMenus
extends CanvasLayer
## In-game menus (E16): the pause menu and the character picker a local player gets
## when they press Start to join. One menu is open at a time and it belongs to one
## device (LocalInputRouter.menu_device), so only its player moves it. Runs while the
## game is paused (Q34).

signal closed

var stack: MenuStack
## The local slot whose menu is open (-1: a joining player who has no slot yet).
var owner_slot: int = -1
var owner_device: int = LocalPlayers.NO_DEVICE
var router: LocalInputRouter = null


func _init() -> void:
	name = "Menus"
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	stack = MenuStack.new()
	add_child(stack)
	stack.emptied.connect(_on_emptied)


func is_open() -> bool:
	return stack.depth() > 0


## Opens `page` for the player in `slot` (or -1) on `device`.
func open(page: MenuPage, slot: int, device: int) -> void:
	if is_open():
		stack.clear()
	owner_slot = slot
	owner_device = device
	if router != null:
		router.menu_device = device
	stack.push(page)
	Sfx.play("ui.toggle")


func push(page: MenuPage) -> void:
	stack.push(page)


func close() -> void:
	if is_open():
		stack.clear()
		_on_emptied()


func _on_emptied() -> void:
	if router != null:
		router.menu_device = LocalInputRouter.ANY_DEVICE
	owner_slot = -1
	owner_device = LocalPlayers.NO_DEVICE
	closed.emit()
