class_name AimAssist
extends RefCounted
## Lightweight aim assist by angular remapping (docs/systems/combat.md, Controls).
##
## Each target in range gets a window of stick angles around it. Inside the window the
## stick's angle is bent towards the target: a wide band of stick angles points at it,
## and the angles at the window's edges are crossed faster to make up for it. Outside
## every window the aim is the stick's own angle. The mapping is continuous and keeps
## every direction reachable, so the aim never sticks to a target or jumps; it only
## makes the stick's directions near a target more precise. Windows that overlap are
## split halfway between their targets.
##
## Angles are radians in the fighters' convention: atan2(x, z).

## Targets further than this get no window.
const RANGE: float = 18.0
## A window spans about this many metres either side of its target, as an angle at the
## target's distance, kept within MIN_WINDOW and MAX_WINDOW.
const WINDOW_WIDTH: float = 2.0
## About 8° and 20°.
const MIN_WINDOW: float = 0.14
const MAX_WINDOW: float = 0.35
## How hard a window bends the aim: 1 is no assist, 2 points the window's inner half of
## stick angles at its inner quarter.
const PULL: float = 2.0


## Half-width of a target's window at `distance`.
static func window(distance: float) -> float:
	return clampf(atan2(WINDOW_WIDTH, distance), MIN_WINDOW, MAX_WINDOW)


## Remaps the stick angle `raw` around targets at `angles`, whose windows have the
## half-widths in `windows`.
static func remap(raw: float, angles: PackedFloat64Array, windows: PackedFloat64Array) -> float:
	for i: int in angles.size():
		var left: float = windows[i]
		var right: float = windows[i]
		for j: int in angles.size():
			if j == i:
				continue
			var gap: float = angle_difference(angles[i], angles[j])
			if gap >= 0.0:
				right = minf(right, gap * 0.5)
			else:
				left = minf(left, -gap * 0.5)
		var offset: float = angle_difference(angles[i], raw)
		if offset >= 0.0 and offset < right:
			return angles[i] + right * pow(offset / right, PULL)
		if offset < 0.0 and -offset < left:
			return angles[i] - left * pow(-offset / left, PULL)
	return raw
