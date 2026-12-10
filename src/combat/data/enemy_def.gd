class_name EnemyDef
extends Resource
## A prototype enemy (docs/content/enemies/).

enum Behaviour {
	## Closes to attack range and attacks.
	CHASE,
	## Holds about preferred_range from its target, backing off inside retreat_range.
	KEEP_DISTANCE,
}

@export var display_name: String = ""
@export var color: Color = Color.WHITE
@export var max_hp: float = 100.0
@export_range(0.0, 1.0, 0.01) var defense: float = 0.0
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var move_speed: float = 4.0
@export_range(0.1, 3.0, 0.05, "suffix:m") var body_radius: float = 0.4
@export_range(0.2, 5.0, 0.05, "suffix:m") var body_height: float = 1.6
@export var behaviour: Behaviour = Behaviour.CHASE
@export var attack: ActionSpec
## Starts attacking within this distance of its target.
@export_range(0.0, 50.0, 0.1, "suffix:m") var attack_range: float = 1.5
@export_range(0.0, 50.0, 0.1, "suffix:m") var preferred_range: float = 8.0
@export_range(0.0, 50.0, 0.1, "suffix:m") var retreat_range: float = 5.0
## Blocks whenever it isn't attacking.
@export var guard: GuardSpec
## Seconds stunned when a player parries its attack; 0 means parries do nothing special.
@export_range(0.0, 10.0, 0.1, "suffix:s") var stun_when_parried: float = 0.0
## The first attack after moving waits a random 0..this, so groups don't strike in lockstep.
@export_range(0.0, 5.0, 0.05, "suffix:s") var first_attack_delay_max: float = 0.6
