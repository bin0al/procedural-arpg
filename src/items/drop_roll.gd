class_name DropRoll
extends RefCounted
## One player's drop from one enemy (Q38, Q33), as a pure function of the enemy's loot,
## the party's bonuses and two random streams: one for the item, one for gold, so a
## change in one never shifts the other (CLAUDE.md, Determinism). The host keeps a pair
## of streams per player (GameSession), so each player's drops replay from the seed.
##
## The item:
## 1. Whether one drops: the enemy's drop chance.
## 2. Its rarity, among the enemy's rarities that have any item (in its own pool or the
##    global one); the rest keep their proportions. Drop rarity then shifts the weights
##    towards an even split: with the summed bonus b, t = b / (1 + b), and each weight
##    is (1 - t) × its share + t × an even share (a placeholder curve, Leaning).
## 3. Its pool: the enemy's own items of that rarity with ItemCatalog.own_pool_share
##    (70%), else the global pool; whichever is empty gives way to the other.
## 4. The item, evenly from the pool, and its appearance seed.
## Gold: a roll in the enemy's range, times 1 + the party's gold find (Q33).

class Drop:
	## "" when no item dropped.
	var item_id: String = ""
	var item_seed: int = 0
	var gold: int = 0
	var rarity: String = ""


## `rarity_bonus` and `gold_bonus` are the summed party and world bonuses (+50% is 0.5).
static func roll(loot: EnemyLoot, catalog: ItemCatalog, item_rng: RandomNumberGenerator, gold_rng: RandomNumberGenerator, rarity_bonus: float = 0.0, gold_bonus: float = 0.0) -> Drop:
	var out: Drop = Drop.new()
	if loot == null:
		return out
	if loot.gold_max > 0:
		var gold: int = gold_rng.randi_range(loot.gold_min, loot.gold_max)
		out.gold = floori(float(gold) * maxf(1.0 + gold_bonus, 0.0))
	if loot.drop_chance <= 0.0 or item_rng.randf() >= loot.drop_chance:
		return out
	var weights: Dictionary[String, float] = rarity_weights(loot, catalog, rarity_bonus)
	if weights.is_empty():
		return out
	out.rarity = _pick_weighted(weights, item_rng.randf())
	var own: PackedStringArray = loot.own_pool(out.rarity, catalog)
	var global_items: PackedStringArray = catalog.global_pool(out.rarity)
	var pick_roll: float = item_rng.randf()
	var pool: PackedStringArray = own
	if own.is_empty() or (not global_items.is_empty() and pick_roll >= catalog.own_pool_share):
		pool = global_items
	out.item_id = pool[item_rng.randi_range(0, pool.size() - 1)]
	out.item_seed = make_seed(item_rng)
	return out


## Each rarity the enemy can drop and has items for -> its chance (summing to 1), after
## the drop rarity bonus.
static func rarity_weights(loot: EnemyLoot, catalog: ItemCatalog, rarity_bonus: float) -> Dictionary[String, float]:
	var shares: Dictionary[String, float] = {}
	var total: float = 0.0
	for rarity: ItemCatalog.Rarity in catalog.rarities:
		if not loot.rarities.has(rarity.id) or rarity.share <= 0.0:
			continue
		if loot.own_pool(rarity.id, catalog).is_empty() and catalog.global_pool(rarity.id).is_empty():
			continue
		shares[rarity.id] = rarity.share
		total += rarity.share
	if shares.is_empty():
		return shares
	var bonus: float = maxf(rarity_bonus, 0.0)
	var t: float = bonus / (1.0 + bonus)
	var even: float = 1.0 / shares.size()
	for rarity_id: String in shares:
		shares[rarity_id] = (1.0 - t) * shares[rarity_id] / total + t * even
	return shares


## A non-negative 63-bit seed from two draws.
static func make_seed(rng: RandomNumberGenerator) -> int:
	return (int(rng.randi() & 0x7fffffff) << 32) | int(rng.randi())


static func _pick_weighted(weights: Dictionary[String, float], roll: float) -> String:
	var last: String = ""
	for key: String in weights:
		last = key
		roll -= weights[key]
		if roll < 0.0:
			return key
	return last
