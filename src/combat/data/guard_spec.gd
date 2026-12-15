class_name GuardSpec
extends Resource
## Block and parry values for a weapon or shield (docs/systems/combat.md, Block and
## parry). A parry is a block whose button went down within parry_window of the hit.

## Damage removed by a block, 0..1. Defense and block don't stack: the higher applies.
@export_range(0.0, 1.0, 0.01) var block_reduction: float = 0.8
@export_range(0.0, 1.0, 0.01) var parry_reduction: float = 1.0
## 0 means this guard can't parry (enemies).
@export_range(0.0, 1.0, 0.01, "suffix:s") var parry_window: float = 0.2
## Movement speed multiplier while guarding.
@export_range(0.0, 1.0, 0.05) var move_factor: float = 0.7
## The guard covers hits from within this arc around the facing.
@export_range(0.0, 360.0, 1.0, "suffix:°") var arc_degrees: float = 180.0
@export var mp_on_block: float = 0.0
@export var mp_on_parry: float = 0.0
## How a character shows it: a guard motion in data/animation/motions.json (MotionTable).
@export var motion: StringName = &""
