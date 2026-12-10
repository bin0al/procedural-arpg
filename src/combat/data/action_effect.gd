class_name ActionEffect
extends Resource
## What an action does. begin() runs as the active phase starts, release() as it ends.
## release() returns how many targets were hit, since hit-stop only follows a hit.
## `spec` is null when a consumable uses the effect directly.


func can_start(_user: Fighter) -> bool:
	return true


func begin(_user: Fighter, _spec: ActionSpec) -> void:
	pass


func release(_user: Fighter, _spec: ActionSpec) -> int:
	return 0
