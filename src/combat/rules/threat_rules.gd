class_name ThreatRules
extends RefCounted
## Threat placeholders (Q28, docs/systems/combat.md, Enemies). An enemy notices a
## character within a detection range set by the character's own threat plus the
## enemy's threat toward them, and follows an engaged target to LEASH_FACTOR times
## that. An enemy's threat toward a character rises with damage the character deals it
## and with every enemy death it witnesses (for the whole party); it holds for
## THREAT_HOLD after rising, or after the character last hurt an enemy near it, then
## halves every THREAT_HALF_LIFE. Pure functions; numbers to tune.

const DETECTION_BASE: float = 4.0
const DETECTION_PER_THREAT: float = 0.6
const DETECTION_MAX: float = 20.0
## An engaged enemy follows its target out to this multiple of the detection range.
const LEASH_FACTOR: float = 2.0
const THREAT_PER_DAMAGE: float = 0.1
## Threat an enemy's death adds toward every party member, for each enemy within
## WITNESS_RADIUS of it.
const DEATH_THREAT: float = 8.0
const WITNESS_RADIUS: float = 12.0
const THREAT_HOLD: float = 5.0
const THREAT_HALF_LIFE: float = 4.0
## Threat below this is forgotten.
const THREAT_FLOOR: float = 0.05
## Extra score for the current target, so enemies don't flicker between players.
const TARGET_STICKINESS: float = 3.0
## Score lost per metre of distance, so nearer characters win close calls.
const DISTANCE_WEIGHT: float = 0.5


static func detection_radius(threat: float) -> float:
	return minf(DETECTION_BASE + DETECTION_PER_THREAT * maxf(threat, 0.0), DETECTION_MAX)


## How far an enemy notices (or, engaged, keeps following) a character with this much
## threat toward it: their own plus the enemy's.
static func awareness_radius(threat: float, engaged: bool) -> float:
	return detection_radius(threat) * (LEASH_FACTOR if engaged else 1.0)


## The least threat whose detection radius reaches `distance` (more than DETECTION_MAX
## can't be reached; this returns what would, uncapped).
static func threat_to_detect(distance: float) -> float:
	return maxf(0.0, (distance - DETECTION_BASE) / DETECTION_PER_THREAT)


static func target_score(threat: float, distance: float, is_current: bool) -> float:
	return threat - distance * DISTANCE_WEIGHT + (TARGET_STICKINESS if is_current else 0.0)


## `value` after `dt` seconds of decay.
static func decay(value: float, dt: float) -> float:
	return value * pow(0.5, dt / THREAT_HALF_LIFE)
