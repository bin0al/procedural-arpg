class_name ReductionLayer
extends RefCounted
## One layer of damage reduction (Q37): an armour piece, a defensive buff, a block or an
## enemy's inherent resistance. Layers multiply (DamageRules.reduce). Tag modifiers live
## inside a layer: 40% with -10% lightning resists lightning hits by 30%.

## Fraction of damage removed, 0..1.
var amount: float = 0.0
## Tag -> added to `amount` against hits carrying that tag. Negative is weaker.
var tag_mods: Dictionary[StringName, float] = {}


func _init(fraction: float = 0.0, mods: Dictionary[StringName, float] = {}) -> void:
	amount = fraction
	tag_mods = mods


## What this layer removes from a hit with these tags, -1..1 (below 0 adds damage).
func against(tags: Array[StringName]) -> float:
	var value: float = amount
	for tag: StringName in tags:
		value += tag_mods.get(tag, 0.0)
	return clampf(value, -1.0, 1.0)
