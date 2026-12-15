class_name GroundDrop
extends RefCounted
## An item or gold on the ground (E11, Q33). Drops from enemies and chests belong to one
## player: only their machine is told of them and only they can pick them up. Drops a
## player makes on purpose belong to nobody: every machine sees them and anyone can
## pick them up.

var id: int = 0
var position: Vector3 = Vector3.ZERO
## Null for gold.
var item: Item = null
var gold: int = 0
## The owner's local slot on the machine that sees it; -1 for anyone's.
var owner_slot: int = -1
## Host only: the owning character's id ("" for anyone's), and the region visit it
## belongs to.
var owner_id: String = ""
var visit: int = 0
## Dropped on purpose by a player (anyone may take it). Picked up with Interact; only
## an enemy's gold is collected by walking over it.
var dropped_by_player: bool = false


func is_public() -> bool:
	return owner_slot < 0 and owner_id.is_empty()


## What it is, for messages: an item's name, or "12 gold".
func describe(catalog: ItemCatalog = null) -> String:
	return item.display_name(catalog) if item != null else "%d gold" % gold
