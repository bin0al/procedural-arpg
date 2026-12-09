class_name BuildInfo
extends RefCounted
## Identifies which build is running. CI appends a [build_info] section to its workspace
## copy of project.godot before exporting; local runs report "dev".

const COMMIT_SETTING: String = "build_info/commit"
const DATE_SETTING: String = "build_info/date"


static func commit() -> String:
	return str(ProjectSettings.get_setting(COMMIT_SETTING, "dev"))


static func date() -> String:
	return str(ProjectSettings.get_setting(DATE_SETTING, ""))


## "abc1234 (2026-12-09 14:42 UTC)" for CI builds, "dev" locally.
static func describe() -> String:
	var built: String = date()
	return commit() if built.is_empty() else "%s (%s)" % [commit(), built]
