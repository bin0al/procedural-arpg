class_name ReloadEffect
extends ActionEffect
## Loads the current weapon (crossbows) as the active phase ends.


func can_start(user: Fighter) -> bool:
	return not user.is_loaded()


func release(user: Fighter, _spec: ActionSpec) -> int:
	user.set_loaded(true)
	return 0
