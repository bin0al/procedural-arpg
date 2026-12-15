class_name CharacterAnimator
extends RefCounted
## Decides what a player's body shows, from the fighter's state alone: the same state a
## replica gets from snapshots, so remote players animate the same way. Presentation
## only; it never changes the fighter. FighterView calls update() each frame and hands
## the result to its BodyView.
##
## In order of precedence: dead (lying, or the death clip if they died standing),
## down (IdleToLay), the current action (its motion, phases stretched onto the
## timeline), a raised guard, getting up after a revive (LayToIdle), a hit react, and
## otherwise nothing (locomotion only). Actions use the upper body while moving and
## the whole body standing still.

## Below this ground speed (m/s) a character counts as standing still.
const STILL_SPEED: float = 0.6

var table: MotionTable
## What to show this frame: the pose (empty for locomotion only) and whether it covers
## the whole body.
var pose: MotionTable.ClipTime = MotionTable.ClipTime.new()
var full_body: bool = false
## The action motion in use, if any (null for an action without one).
var motion: MotionTable.ActionMotion = null
## Counts actions started, so swings alternate between a motion's variants.
var actions_started: int = 0

var _seen: bool = false
var _was_downed: bool = false
var _was_dead: bool = false
var _down_age: float = INF
var _dead_age: float = INF
## Died lying down (after being down), so they stay lying.
var _died_lying: bool = true
var _revive_age: float = INF
var _hit_age: float = INF
var _last_phase: ActionTimeline.Phase = ActionTimeline.Phase.IDLE
var _last_spec: ActionSpec = null
var _last_elapsed: float = 0.0


func _init(motion_table: MotionTable = null) -> void:
	table = motion_table if motion_table != null else MotionTable.shared()


## A hit landed on the character: a hit react, unless something else is showing.
func on_hit(result: HitResult) -> void:
	if result.blocked or result.parried or result.periodic or result.killed:
		return
	_hit_age = 0.0


## Works out `pose` and `full_body` for `player`, `delta` seconds after the last call,
## moving at `speed` m/s.
func update(player: PlayerFighter, delta: float, speed: float) -> void:
	var moving: bool = speed > STILL_SPEED
	_track_transitions(player, delta)
	_track_action(player.timeline)
	pose = MotionTable.ClipTime.new()
	full_body = not moving
	motion = null
	if player.dead:
		full_body = true
		pose = table.down.at_share(1.0) if _died_lying else table.death.at(_dead_age)
		return
	if player.downed:
		full_body = true
		pose = table.down.at(_down_age * table.down_speed)
		return
	var timeline: ActionTimeline = player.timeline
	if not timeline.is_idle():
		_revive_age = INF
		_hit_age = INF
		motion = table.actions.get(timeline.spec.motion) as MotionTable.ActionMotion
		if motion != null:
			pose = motion.pose(actions_started, timeline.phase, timeline.progress(), timeline.phase_length())
		return
	if player.guard != null:
		_revive_age = INF
		var guard_motion: MotionTable.GuardMotion = table.guards.get(player.guard.motion) as MotionTable.GuardMotion
		if guard_motion != null:
			var age: float = player.guard_age() if player.world != null else 0.0
			pose = guard_motion.pose(age, DamageRules.is_parry(age, player.parry_window(player.guard)))
		return
	if _revive_age < table.revive.length():
		if moving:
			_revive_age = INF
		else:
			full_body = true
			pose = table.revive.at(_revive_age)
			return
	if _hit_age < table.hit.length():
		pose = table.hit.at(_hit_age)


func _track_transitions(player: PlayerFighter, delta: float) -> void:
	_down_age += delta
	_dead_age += delta
	_revive_age += delta
	_hit_age += delta
	if player.downed and not _was_downed:
		# Already down when first seen: lying from the start.
		_down_age = 0.0 if _seen else INF
		_hit_age = INF
	if player.dead and not _was_dead:
		_dead_age = 0.0 if _seen else INF
		_died_lying = _was_downed or not _seen
		_hit_age = INF
	if _was_downed and not player.downed and not player.dead:
		_revive_age = 0.0
	if not player.dead and not player.downed:
		_died_lying = true
	_was_downed = player.downed
	_was_dead = player.dead
	_seen = true


## Counts a new action when one starts: from idle, out of another's recovery, or a
## different spec.
func _track_action(timeline: ActionTimeline) -> void:
	var phase: ActionTimeline.Phase = timeline.phase
	var starting: bool = phase == ActionTimeline.Phase.WIND_UP or phase == ActionTimeline.Phase.ACTIVE
	var was_finishing: bool = _last_phase == ActionTimeline.Phase.IDLE \
			or _last_phase == ActionTimeline.Phase.RECOVERY or _last_phase == ActionTimeline.Phase.HIT_STOP
	var restarted: bool = phase == ActionTimeline.Phase.WIND_UP and _last_phase == ActionTimeline.Phase.WIND_UP \
			and timeline.elapsed + ActionTimeline.EPSILON < _last_elapsed
	if starting and (was_finishing or restarted or timeline.spec != _last_spec):
		actions_started += 1
	_last_phase = phase
	_last_spec = timeline.spec
	_last_elapsed = timeline.elapsed
