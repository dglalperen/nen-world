class_name SnapshotBuffer
extends RefCounted
## Snapshots of one remote player, played back a little in the past so there
## are always two to interpolate between.
##
## Clocks: each snapshot carries the sender's clock (ms). The offset to the
## local clock is estimated from arrivals: it follows a faster arrival quickly
## and a slower one only slowly, so it settles near the quickest transit and
## jitter is absorbed by `delay_ms` instead of showing as stutter (a jump far
## beyond jitter is followed faster). Playback runs at
## `local - offset - delay_ms` on the sender's clock.
##
## Gaps: past the newest snapshot the body carries on along its velocity for
## at most `max_extrapolate_ms`, then holds. A strike keeps playing on its own
## timeline (it started at a known moment), whatever the gap.
##
## Jitter buffer (`adaptive`): the delay follows the link. Each arrival's
## lateness against the quickest transit (capped: a hitch isn't jitter)
## feeds a peak that decays over a couple of seconds, and
## the snapshots' spacing (30 Hz near, fewer a second for far players) an
## average interval; the delay aims for 1.6 intervals plus that peak, inside
## [min_delay_ms, max_delay_ms]. It grows quickly (a worse link shows at once
## as stutter) and shrinks slowly (60 and 15 ms per second: playback runs at
## most 6 % slow or 1.5 % fast while it moves).

## How far behind the sender playback runs (ms).
var delay_ms := 100.0
## Longest a body is carried on past the last snapshot (ms).
var max_extrapolate_ms := 250.0
## Snapshots older than this behind the newest are dropped (ms).
var keep_ms := 1500.0
## Two snapshots further apart than this (m) are a teleport: no blending
## through the space between them.
var teleport_distance := 4.0
const MAX_SNAPSHOTS := 64

## Playback never speeds up or slows down by more than this share while it
## follows a new offset estimate (a smooth slew instead of a hop).
var max_slew := 0.08

## The delay adapts to the link (see the header); false keeps `delay_ms`.
var adaptive := true
var min_delay_ms := 50.0
var max_delay_ms := 300.0
## What the adaptive delay aims for now (ms).
var target_delay_ms := 100.0
## Average spacing of the snapshots on the sender's clock (ms), and the
## decaying peak of how late they came (ms), for the jitter buffer and logs.
var interval_ms := 33.3
var jitter_ms := 0.0
## Snapshots that arrived later than the playback point (shown too late to
## be interpolated: the delay was too short).
var late_count := 0
## An estimate further off than this (ms) is jumped to at once.
var snap_ms := 250.0

var _snapshots: Array[NetSnapshot] = []
var _offset := 0.0
var _offset_ready := false
## The offset playback actually uses: slewed toward `_offset`.
var _applied := 0.0
var _applied_ready := false
var _last_local := 0.0
## Seconds of extrapolation in the last sample (0 when interpolating), for tests and logs.
var last_extrapolated_ms := 0.0


func is_empty() -> bool:
	return _snapshots.is_empty()


func size() -> int:
	return _snapshots.size()


func newest() -> NetSnapshot:
	return null if _snapshots.is_empty() else _snapshots.back()


## Estimated local-minus-sender clock offset (ms).
var offset_ms: float:
	get: return _offset


## Adds a snapshot that arrived at `local_ms` (local clock). Returns false if
## it was stale (not newer than what is already buffered).
func push(snapshot: NetSnapshot, local_ms: float) -> bool:
	if not _snapshots.is_empty() and snapshot.time_ms <= _snapshots.back().time_ms:
		return false
	var sample := local_ms - snapshot.time_ms
	if not _offset_ready:
		_offset = sample
		_offset_ready = true
	elif sample < _offset:
		_offset = lerpf(_offset, sample, 0.5)
	elif sample - _offset > delay_ms * 0.5:
		# Far later than jitter explains: the sender's clock fell behind (it
		# dropped ticks in a long hitch) or the route got slower. Catch up
		# within a few snapshots instead of extrapolating for seconds.
		_offset = lerpf(_offset, sample, 0.15)
	else:
		_offset = lerpf(_offset, sample, 0.02)
	if not _snapshots.is_empty():
		var gap: float = snapshot.time_ms - _snapshots.back().time_ms
		if gap > 0.0 and gap < 1000.0:
			interval_ms = lerpf(interval_ms, gap, 0.08)
	# A hitch (a slow frame, a load) is not jitter: capped, and the peak
	# decays within a couple of seconds.
	var lateness := clampf(sample - _offset, 0.0, 200.0)
	jitter_ms = maxf(lateness, jitter_ms * 0.985)
	target_delay_ms = clampf(interval_ms * 1.6 + jitter_ms + 8.0, min_delay_ms, max_delay_ms)
	if _applied_ready and snapshot.time_ms < local_ms - _applied - delay_ms:
		late_count += 1
	_snapshots.append(snapshot)
	var cutoff := snapshot.time_ms - keep_ms
	while _snapshots.size() > MAX_SNAPSHOTS or (_snapshots.size() > 2 and _snapshots[1].time_ms < cutoff):
		_snapshots.pop_front()
	return true


## Sender-clock playback time for the local time `local_ms`. Call once per
## tick with a rising `local_ms`: the offset in use slews toward the estimate.
func render_time(local_ms: float) -> float:
	if not _applied_ready or absf(_offset - _applied) > snap_ms:
		_applied = _offset
		_applied_ready = true
	else:
		var elapsed := maxf(0.0, local_ms - _last_local)
		_applied = move_toward(_applied, _offset, elapsed * max_slew)
		if adaptive and _last_local > 0.0:
			var rate := 0.06 if target_delay_ms > delay_ms else 0.015
			delay_ms = move_toward(delay_ms, target_delay_ms, elapsed * rate)
	_last_local = maxf(_last_local, local_ms)
	return local_ms - _applied - delay_ms


## The player as they were at `render_ms` (sender clock); null while empty.
func sample(render_ms: float) -> NetSnapshot:
	last_extrapolated_ms = 0.0
	if _snapshots.is_empty():
		return null
	var first: NetSnapshot = _snapshots[0]
	var last: NetSnapshot = _snapshots.back()
	var s: NetSnapshot
	if render_ms <= first.time_ms:
		s = first.copy()
		_resolve_strike(s, null, first, render_ms)
		return s
	if render_ms >= last.time_ms:
		s = last.copy()
		var ahead := render_ms - last.time_ms
		var carry := minf(ahead, max_extrapolate_ms) / 1000.0
		last_extrapolated_ms = ahead
		s.position += Vector3(s.velocity.x, 0.0 if s.on_floor else s.velocity.y, s.velocity.z) * carry
		s.time_ms = render_ms
		_resolve_strike(s, last, null, render_ms)
		return s
	# Binary search for the pair around render_ms.
	var lo := 0
	var hi := _snapshots.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if _snapshots[mid].time_ms <= render_ms:
			lo = mid
		else:
			hi = mid
	var a: NetSnapshot = _snapshots[lo]
	var b: NetSnapshot = _snapshots[hi]
	var t := (render_ms - a.time_ms) / maxf(b.time_ms - a.time_ms, 0.001)
	if a.position.distance_to(b.position) > teleport_distance:
		s = (a if t < 0.5 else b).copy()
		s.time_ms = render_ms
	else:
		s = NetSnapshot.blend(a, b, t)
	_resolve_strike(s, a, b, render_ms)
	return s


## The strike at `render_ms` from the snapshots on either side: the later
## one's strike once it has started, otherwise the earlier one's, carried on
## by the clock. (A strike's time comes from when it began, not from
## blending, so a jab that starts between two snapshots isn't smeared.)
static func _resolve_strike(s: NetSnapshot, before: NetSnapshot, after: NetSnapshot, render_ms: float) -> void:
	s.strike_kind = NetSnapshot.NO_STRIKE
	s.strike_time = 0.0
	if after and after.strike_kind != NetSnapshot.NO_STRIKE and render_ms >= after.strike_start_ms:
		s.strike_kind = after.strike_kind
		s.strike_time = (render_ms - after.strike_start_ms) / 1000.0
	elif before and before.strike_kind != NetSnapshot.NO_STRIKE:
		s.strike_kind = before.strike_kind
		s.strike_time = (render_ms - before.strike_start_ms) / 1000.0


func clear() -> void:
	_snapshots.clear()
	_offset_ready = false
	_applied_ready = false
	last_extrapolated_ms = 0.0
