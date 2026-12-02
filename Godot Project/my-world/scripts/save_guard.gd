extends Node

# Autoload "SaveGuard", first in the list so it runs before anything else can read or write user://.
#
# Tests, capture tools and other checks under res://tools/ play with the save and settings on purpose. Run against
# Hayden's real save folder they have overwritten save.json (more than once) and settings.cfg (2 Dec 2026, which had
# no backup). So those tools only ever run in a separate test profile: tools/quiet_run.py points Godot's data folder
# (APPDATA on Windows, XDG_DATA_HOME on Linux) at .godot_test_profile/<name>/ in the repo, and user:// moves there
# with everything in it. If one is started any other way, this stops it before it can touch a file.
#
# Same idea as the XDG_DATA_HOME wrappers other Godot projects use for headless tests (abagames/headless-godot-skill-kit,
# vahokif/I26 tools/shot.sh); this guard adds the "can't forget it" part.
#
# Tools that are meant to read the real folder (they never write the save) are let through: builders, the make_ and
# dump_ tools, setup_input and playtest_report. Playing the game, in the editor or the exported .exe, is never stopped.

const PROFILE_MARK := "godot_test_profile"
const ALLOWED_PREFIXES := ["build_", "make_", "dump_", "setup_", "playtest_report", "compress_", "fetch_", "theme"]


func _init() -> void:
	var tool := tool_script()
	if tool == "" or in_test_profile() or _allowed(tool):
		return
	var msg := ("SAVE GUARD: %s would run in your real save folder (%s), so it was stopped before touching anything. "
		+ "Run it through tools/quiet_run.py, which gives it its own test profile.") % [tool, OS.get_user_data_dir()]
	# printerr isn't buffered, so the message survives the hard stop below even when the output is piped.
	printerr(msg)
	push_error(msg)
	# A hard stop, right here: quitting the tree the normal way would still let the tool's _initialize() and the other
	# autoloads' start-up run first. It has to end with a failing exit code, so a runner that only checks that sees
	# the run failed: OS.kill ends a Windows process with 0, but taskkill /F ends it with 1 (Linux: OS.kill gives 137).
	var pid := OS.get_process_id()
	if OS.get_name() == "Windows":
		OS.execute("taskkill", ["/F", "/PID", str(pid)])
	OS.kill(pid)


# The res://tools/ script this run was started with (--script), or "" when the game itself is running.
static func tool_script() -> String:
	var loop := Engine.get_main_loop()
	if loop == null:
		return ""
	var s := loop.get_script() as Script
	if s == null or not s.resource_path.begins_with("res://tools/"):
		return ""
	return s.resource_path.get_file()


static func in_test_profile() -> bool:
	return OS.get_user_data_dir().replace("\\", "/").contains(PROFILE_MARK)


static func _allowed(tool: String) -> bool:
	for p in ALLOWED_PREFIXES:
		if tool.begins_with(p):
			return true
	return false
