class_name PlayerClassDef
extends Resource
## A throwaway D1 test class: stats, weapons, skills and items in one flat definition
## (docs/content/classes/). The real item, stat and class systems replace these.

@export var display_name: String = ""
@export var color: Color = Color.WHITE
@export_group("Stats")
@export var max_hp: float = 1000.0
@export var max_mp: float = 100.0
## Damage reduction from armour, 0..1: one layer (Q37) until gear (E11) gives each
## piece its own.
@export_range(0.0, 1.0, 0.01) var defense: float = 0.3
## Movement speed only, as a fraction of the baseline: 0.1 is +10%. Adds to the
## MOVE_SPEED bonus from attributes.
@export_range(-0.9, 2.0, 0.01) var move_speed_bonus: float = 0.0
## Attention drawn before doing anything; sets how far away enemies notice.
@export var base_threat: float = 10.0
@export_group("Kit")
@export var weapon_sets: Array[WeaponSet] = []
## Skill slots 1-6, in order.
@export var skills: Array[ActionSpec] = []
## D-pad items: up, left, down, right.
@export var items: Array[ConsumableDef] = []
@export_group("MP recovery")
@export var mp_per_hit: float = 0.0
@export var mp_per_kill: float = 0.0
## Per second, while MP is below half.
@export var mp_regen_below_half: float = 0.0
