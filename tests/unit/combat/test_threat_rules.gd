extends GutTest


func test_detection_grows_with_threat_up_to_a_cap() -> void:
	assert_almost_eq(ThreatRules.detection_radius(10.0), 10.0, 0.0001)
	assert_lt(ThreatRules.detection_radius(6.0), ThreatRules.detection_radius(12.0))
	assert_almost_eq(ThreatRules.detection_radius(1000.0), ThreatRules.DETECTION_MAX, 0.0001)


func test_engaged_or_hurt_enemies_follow_further() -> void:
	var base: float = ThreatRules.awareness_radius(10.0, false, 0.0)
	assert_almost_eq(ThreatRules.awareness_radius(10.0, true, 0.0), base * ThreatRules.LEASH_FACTOR, 0.0001)
	assert_gte(ThreatRules.awareness_radius(10.0, false, 5.0), ThreatRules.LEASH_WHEN_HIT)


func test_current_target_and_personal_threat_raise_score() -> void:
	var plain: float = ThreatRules.target_score(10.0, 0.0, 5.0, false)
	assert_gt(ThreatRules.target_score(10.0, 0.0, 5.0, true), plain)
	assert_gt(ThreatRules.target_score(10.0, 4.0, 5.0, false), plain)
	assert_gt(plain, ThreatRules.target_score(10.0, 0.0, 9.0, false), "nearer wins ties")


func test_kill_threat_halves_each_half_life() -> void:
	assert_almost_eq(ThreatRules.decay_kill_threat(8.0, ThreatRules.KILL_THREAT_HALF_LIFE), 4.0, 0.0001)
