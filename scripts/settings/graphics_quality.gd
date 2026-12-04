class_name GraphicsQuality
extends RefCounted
## The graphics detail levels (0 Low .. 3 Ultra) that Settings keeps, for the
## visuals that thin themselves out: vegetation, aura, effects, fog. A class
## (not the autoload's name) so the scripts using it also compile in tests,
## where autoloads are absent: then everything reads High.

const LOW := 0
const MEDIUM := 1
const HIGH := 2
const ULTRA := 3


## Settings' `<part>_quality` (vegetation, aura, effects, fog), High when
## there is no Settings node.
static func level(part: StringName) -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null(^"Settings") if tree else null
	if settings == null:
		return HIGH
	var value: Variant = settings.get(StringName(String(part) + "_quality"))
	return clampi(int(value), LOW, ULTRA) if value != null else HIGH


## Where aura shell layer `index` of `count` sits (0 skin .. 1 outer) at aura
## detail `level`, or -1 when that layer is left out: High and Ultra draw
## every layer, Medium three, Low two (spread over the same depth, so the
## shroud keeps its reach and only loses some of its depth). AuraVisual's
## shells; the mentor's and opponents' can use it too.
static func aura_shell_slot(index: int, count: int, level: int) -> float:
	var layers := count if level >= HIGH else (3 if level == MEDIUM else 2)
	layers = mini(layers, count)
	if layers >= count:
		return float(index) / maxf(count - 1, 1)
	if index == 0:
		return 0.0
	if index == count - 1:
		return 1.0
	# Medium keeps one middle layer (the first), Low none.
	if layers == 3 and index == 1:
		return 0.5
	return -1.0


## Aura wisps' share of their usual amount at aura detail `level`.
static func aura_wisp_share(level: int) -> float:
	return [0.5, 0.75, 1.0, 1.0][clampi(level, LOW, ULTRA)]
