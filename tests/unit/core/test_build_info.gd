extends GutTest


func after_each() -> void:
	ProjectSettings.set_setting(BuildInfo.COMMIT_SETTING, null)
	ProjectSettings.set_setting(BuildInfo.DATE_SETTING, null)


func test_reports_dev_without_stamp() -> void:
	ProjectSettings.set_setting(BuildInfo.COMMIT_SETTING, null)
	ProjectSettings.set_setting(BuildInfo.DATE_SETTING, null)
	assert_eq(BuildInfo.describe(), "dev")


func test_reports_stamped_commit_and_date() -> void:
	ProjectSettings.set_setting(BuildInfo.COMMIT_SETTING, "abc1234")
	ProjectSettings.set_setting(BuildInfo.DATE_SETTING, "2026-12-09 14:42 UTC")
	assert_eq(BuildInfo.describe(), "abc1234 (2026-12-09 14:42 UTC)")
