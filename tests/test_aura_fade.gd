extends SceneTree
## Unit tests for how the aura is hidden and read back:
## - every aura / Hatsu shader multiplies its alpha into the instance's own
##   (`ALPHA *= ...`), so GeometryInstance3D.transparency (HatsuTechnique.
##   fade_tree, In) fades it; a plain `ALPHA = ...` would leave it showing,
## - the Gyo a viewer reads In with (GyoReading.at): full up close,
##   gone far away, shorter and fainter for a novice.
## Run headless:
##   godot --headless --path . --script res://tests/test_aura_fade.gd
## Exits with code 1 if any check fails.

const SHADER_DIR := "res://shaders/"
const FADED_PREFIXES := ["aura_", "hatsu_"]

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_shaders_multiply_alpha()
	_test_gyo_reading()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL ", label, "  ", detail)


func _test_shaders_multiply_alpha() -> void:
	var assign := RegEx.create_from_string("\\bALPHA\\s*=[^=]")
	var dir := DirAccess.open(SHADER_DIR)
	var seen := 0
	for file in dir.get_files():
		if not file.ends_with(".gdshader"):
			continue
		var faded := false
		for prefix: String in FADED_PREFIXES:
			faded = faded or file.begins_with(prefix)
		if not faded:
			continue
		seen += 1
		var code := FileAccess.get_file_as_string(SHADER_DIR + file)
		var lines := code.split("\n")
		var bad := ""
		for i in lines.size():
			var line := lines[i].strip_edges()
			if not line.begins_with("//") and assign.search(line) != null:
				bad += " line %d: %s" % [i + 1, line]
		_check("%s multiplies ALPHA" % file, bad.is_empty(), bad)
	_check("aura and hatsu shaders found", seen >= 10, "found %d" % seen)


func _test_gyo_reading() -> void:
	var close := GyoReading.at(1.0, 1.0, 5.0)
	var far := GyoReading.at(1.0, 1.0, 60.0)
	var novice := GyoReading.at(1.0, 0.4, 20.0)
	var master := GyoReading.at(1.0, 1.0, 20.0)
	_check("full Gyo reads close up", is_equal_approx(close, 1.0), "%.2f" % close)
	_check("nothing read far away", far == 0.0, "%.2f" % far)
	_check("a novice reads less at 20 m", novice < master * 0.5, "novice %.2f master %.2f" % [novice, master])
	_check("no Gyo reads nothing", GyoReading.at(0.0, 1.0, 1.0) == 0.0)
	# With In, what a viewer sees follows their reading (InVeil.visibility).
	var hidden := InVeil.visibility(1.0, GyoReading.at(0.0, 1.0, 3.0))
	var read := InVeil.visibility(1.0, GyoReading.at(1.0, 1.0, 3.0))
	_check("In hides from eyes without Gyo", hidden < 0.3, "%.2f" % hidden)
	_check("Gyo reads In back", read > hidden + 0.3, "hidden %.2f read %.2f" % [hidden, read])
