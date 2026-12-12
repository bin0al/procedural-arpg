class_name GameLaunch
extends RefCounted
## How a game starts (E16): what the main menu chose, or the command line's dev flags.
## The game scene reads it instead of the command line, so both start the same way.
##
## From the menu: a campaign to host (with its owner, who plays first) or a code to
## join as a chosen character, and the device that chose, which becomes the first
## local player. Later local players pick their characters in game (Q21).
## From the command line: `args`, read as before (see combat_arena.gd and SaveSession).

## Flags that mean "start the game", skipping the main menu.
const GAME_FLAGS: PackedStringArray = [
	"--play", "--demo", "--arena", "--campaign=", "--character=", "--host", "--join=",
	"--region=", "--region-seed=", "--world-seed=", "--modifier=",
]

## The dev flags, also read by SaveSession and the world (--map, --no-dither, ...).
var args: PackedStringArray = PackedStringArray()
## The campaign to play (and host), or null: then `args` say (an unsaved session
## without --campaign).
var campaign: CampaignSave = null
## The character that plays first: the campaign's owner, or the joiner's character.
var character: CharacterSave = null
## The device that started the game, joined as the first local player; NO_DEVICE for
## none (the command line: players press Start to join).
var device: int = LocalPlayers.NO_DEVICE
## Open the session to friends at once (Multiplayer → Host, or --host).
var host: bool = false
## Join a friend's session with this code (Multiplayer → Join, or --join=CODE).
var join_code: String = ""
var port: int = JoinCode.DEFAULT_PORT
var upnp: bool = true
## Where saves are kept; null for the default (user://saves). Tests pass their own.
var store: SaveStore = null
## Started from the main menu: local players choose saved characters, and leaving or a
## lost session goes back to the menu.
var from_menu: bool = false


## Whether the command line asks for the game rather than the main menu.
static func wants_game(command_line: PackedStringArray) -> bool:
	for arg: String in command_line:
		for flag: String in GAME_FLAGS:
			if arg == flag or (flag.ends_with("=") and arg.begins_with(flag)):
				return true
	return false


static func from_args(command_line: PackedStringArray) -> GameLaunch:
	var out: GameLaunch = GameLaunch.new()
	out.args = command_line
	for arg: String in command_line:
		if arg.begins_with("--join="):
			out.join_code = arg.trim_prefix("--join=")
		elif arg.begins_with("--port="):
			out.port = int(arg.trim_prefix("--port="))
	out.host = command_line.has("--host")
	out.upnp = not command_line.has("--no-upnp")
	return out


## Plays `campaign` (opening it to friends if `hosting`) as its owner.
static func play(campaign_save: CampaignSave, owner: CharacterSave, by_device: int, hosting: bool) -> GameLaunch:
	var out: GameLaunch = GameLaunch.new()
	out.campaign = campaign_save
	out.character = owner
	out.device = by_device
	out.host = hosting
	out.from_menu = true
	return out


## Joins a friend's session with `code` as `joiner`.
static func join(code: String, joiner: CharacterSave, by_device: int) -> GameLaunch:
	var out: GameLaunch = GameLaunch.new()
	out.join_code = code
	out.character = joiner
	out.device = by_device
	out.from_menu = true
	return out


func has(flag: String) -> bool:
	return args.has(flag)
