class_name ActionSpec
extends Resource
## One timed action: a weapon function, a skill or an enemy attack. Phases run wind-up,
## active, hit-stop (only when something was hit), then recovery. Holding the button
## through recovery chains the next one straight into its active phase, so recovery
## stands in for the wind-up (docs/systems/combat.md, Feel).

@export var display_name: String = ""
@export_group("Timing")
@export_range(0.0, 10.0, 0.01, "suffix:s") var wind_up: float = 0.3
@export_range(0.0, 10.0, 0.01, "suffix:s") var active: float = 0.15
## Freeze after a hit, for the user and each target.
@export_range(0.0, 1.0, 0.01, "suffix:s") var hit_stop: float = 0.1
@export_range(0.0, 10.0, 0.01, "suffix:s") var recovery: float = 0.4
@export var held_repeat_skips_wind_up: bool = true
@export_group("Rules")
## Movement speed multiplier while the action runs; 0 roots the user.
@export_range(0.0, 1.0, 0.05) var move_factor: float = 0.7
## Checked when the action starts, spent when its active phase ends.
@export var mp_cost: float = 0.0
@export_range(0.0, 60.0, 0.1, "suffix:s") var cooldown: float = 0.0
## Taking damage during the wind-up cancels the action.
@export var interrupted_by_damage: bool = false
## A damage reduction layer while the action runs (Q37); negative takes more damage.
@export_range(-1.0, 1.0, 0.01) var defense_change: float = 0.0
@export var effect: ActionEffect
## How a character shows it: an action motion in data/animation/motions.json (MotionTable).
## Empty shows no animation for it (the timing bars still do).
@export var motion: StringName = &""


## Seconds from start to idle.
func total_time(hit: bool, skip_wind_up: bool = false) -> float:
	return (0.0 if skip_wind_up else wind_up) + active + (hit_stop if hit else 0.0) + recovery
