extends Node
## The game's entry point (E16): the main menu, and the game once something is chosen.
## Leaving the game comes back here. Dev flags that start the game (GameLaunch
## .GAME_FLAGS, e.g. `-- --demo`) skip the menu, so iteration stays one command.

const GAME_SCENE: String = "res://src/combat/arena/combat_arena.tscn"

var menu: MainMenu = null
var game: Node = null


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if RoomService.FLAG in args:
		# The room editor's validator page (release web builds can't be told which
		# scene to run).
		get_tree().change_scene_to_file.call_deferred(RoomService.SCENE)
		return
	if GameLaunch.wants_game(args):
		start(GameLaunch.from_args(args))
	else:
		show_menu("")


func show_menu(message: String) -> void:
	get_tree().paused = false
	if game != null:
		game.queue_free()
		game = null
	menu = MainMenu.new()
	menu.name = "MainMenu"
	menu.message = message
	menu.launch_chosen.connect(start)
	add_child(menu)


func start(launch: GameLaunch) -> void:
	if menu != null:
		menu.queue_free()
		menu = null
	game = (load(GAME_SCENE) as PackedScene).instantiate()
	game.set(&"launch", launch)
	game.connect(&"left", show_menu)
	add_child(game)
