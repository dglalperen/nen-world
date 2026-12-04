class_name GyoReading
extends RefCounted
## How much a Gyo reads at a distance: the falloff GyoVision's reveal uses
## (full up to 26 m, gone past 42 m for a master; a novice's clarity reads
## shorter and fainter). AuraVisual judges a remote player's In with the
## local viewer's reading (AuraVisual.viewer_gyo). Pure, for tests.

const NEAR := 26.0
const FAR := 42.0


## Reading of a Gyo of `strength` and `clarity` (0..1) at `distance` m.
static func at(strength: float, clarity: float, distance: float) -> float:
	var near := NEAR * lerpf(0.35, 1.0, clarity)
	var far := FAR * lerpf(0.5, 1.0, clarity)
	return strength * clarity * (1.0 - smoothstep(near, far, distance))
