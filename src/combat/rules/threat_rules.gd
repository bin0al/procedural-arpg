class_name ThreatRules
extends RefCounted
## Threat placeholders (docs/systems/combat.md, Enemies). A character's threat sets how
## far away enemies notice them; damage adds personal threat for the enemy hit; kills
## add threat that fades. Pure functions; numbers to tune.

const DETECTION_BASE: float = 4.0
const DETECTION_PER_THREAT: float = 0.6
const DETECTION_MAX: float = 20.0
## An engaged enemy follows its target out to this multiple of the detection range.
const LEASH_FACTOR: float = 2.0
## An enemy that was hit follows its attacker at least this far (snipers get chased).
const LEASH_WHEN_HIT: float = 30.0
const THREAT_PER_DAMAGE: float = 0.1
const KILL_THREAT: float = 4.0
const KILL_THREAT_HALF_LIFE: float = 6.0
## Extra score for the current target, so enemies don't flicker between players.
const TARGET_STICKINESS: float = 3.0
## Score lost per metre of distance, so nearer characters win close calls.
const DISTANCE_WEIGHT: float = 0.5


static func detection_radius(threat: float) -> float:
	return minf(DETECTION_BASE + DETECTION_PER_THREAT * maxf(threat, 0.0), DETECTION_MAX)


## How far an enemy notices or keeps following a character.
static func awareness_radius(threat: float, engaged: bool, personal: float) -> float:
	var radius: float = detection_radius(threat)
	if engaged:
		radius *= LEASH_FACTOR
	if personal > 0.0:
		radius = maxf(radius, LEASH_WHEN_HIT)
	return radius


static func target_score(threat: float, personal: float, distance: float, is_current: bool) -> float:
	return threat + personal - distance * DISTANCE_WEIGHT + (TARGET_STICKINESS if is_current else 0.0)


static func decay_kill_threat(value: float, dt: float) -> float:
	return value * pow(0.5, dt / KILL_THREAT_HALF_LIFE)
