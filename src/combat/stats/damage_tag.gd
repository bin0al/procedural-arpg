class_name DamageTag
extends RefCounted
## Tags every damage source carries (Q37). Attributes care about these three; the list
## grows when effects that care about a tag arrive (elements with the first affixes).

const MELEE: StringName = &"melee"
const RANGED: StringName = &"ranged"
const MAGIC: StringName = &"magic"
const ALL: Array[StringName] = [MELEE, RANGED, MAGIC]


## The stat that raises damage with this tag, or &"" if none does.
static func damage_stat(tag: StringName) -> StringName:
	match tag:
		MELEE:
			return Stat.MELEE_DAMAGE
		RANGED:
			return Stat.RANGED_DAMAGE
		MAGIC:
			return Stat.MAGIC_DAMAGE
	return &""
