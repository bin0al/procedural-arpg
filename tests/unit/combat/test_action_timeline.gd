extends GutTest
## ActionTimeline against the D1 feel numbers. ActionSpec's defaults are the average
## character's straightsword: 0.3 s wind-up, 0.15 s swing, 0.1 s hit-stop, 0.4 s recovery.

const STEP: float = 1.0 / 60.0

var timeline: ActionTimeline
var begins: Array[int] = [0]
var releases: Array[int] = [0]
var hits_to_report: int = 1


func before_each() -> void:
	timeline = ActionTimeline.new()
	begins[0] = 0
	releases[0] = 0
	hits_to_report = 1


func test_first_attack_from_idle_takes_095_seconds() -> void:
	timeline.start(ActionSpec.new())
	assert_almost_eq(_run_to_idle(), 0.95, STEP * 0.5)
	assert_eq(begins[0], 1, "active phase began once")
	assert_eq(releases[0], 1, "released once")


func test_a_miss_has_no_hit_stop() -> void:
	hits_to_report = 0
	timeline.start(ActionSpec.new())
	assert_almost_eq(_run_to_idle(), 0.85, STEP * 0.5)


func test_held_follow_up_skips_wind_up() -> void:
	timeline.start(ActionSpec.new(), true)
	assert_almost_eq(_run_to_idle(), 0.65, STEP * 0.5)


func test_held_skip_is_ignored_when_the_spec_forbids_it() -> void:
	var spec: ActionSpec = ActionSpec.new()
	spec.held_repeat_skips_wind_up = false
	assert_almost_eq(spec.total_time(true, false), 0.95, 0.0001)
	assert_almost_eq(spec.total_time(true, true), 0.65, 0.0001, "total_time reports the skip; Fighter decides")


func test_finishing_mid_step_reports_leftover_time() -> void:
	timeline.start(ActionSpec.new())
	var leftover: float = timeline.advance(1.0, _on_begin, _on_release)
	assert_almost_eq(leftover, 0.05, 0.0001)
	assert_true(timeline.is_idle())


func test_release_reports_hits_and_enters_hit_stop() -> void:
	timeline.start(ActionSpec.new())
	timeline.advance(0.46, _on_begin, _on_release)
	assert_eq(timeline.phase, ActionTimeline.Phase.HIT_STOP)
	assert_eq(timeline.hits, 1)


func test_cancel_from_release_callback_stops_the_action() -> void:
	timeline.start(ActionSpec.new())
	var cancel: Callable = func() -> int:
		timeline.cancel()
		return 1
	assert_gte(timeline.advance(1.0, _on_begin, cancel), 0.0)
	assert_true(timeline.is_idle())


func _run_to_idle() -> float:
	var steps: int = 0
	while steps < 10000:
		steps += 1
		var leftover: float = timeline.advance(STEP, _on_begin, _on_release)
		if leftover >= 0.0:
			return steps * STEP - leftover
	return INF


func _on_begin() -> void:
	begins[0] += 1


func _on_release() -> int:
	releases[0] += 1
	return hits_to_report
