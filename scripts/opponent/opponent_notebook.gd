class_name OpponentNotebook
extends RefCounted
## What a sparring partner notices about how its opponent fights, over one
## bout: habits it can turn against them (and says so afterwards on the
## post-bout card). Pure logic: SparringPartner reports what it sees, the
## brain reads habit() to adapt, notes() writes the card. Unit-tested in
## tests/test_opponent.gd.
##
## Habits (habit(id), 0..1 how sure it is):
##   drops_guard  no guard comes up in the beat after their blow ends
##   ko_tell      Ko gathered long enough to read
##   in_user      hides the aura with In
##   ranged       Hatsu from range (shot, beam, seeker, chain)
##   field        Hatsu that fills a zone
##   control      Hatsu that takes the body over
##   kites        keeps out of reach for long stretches
##   rushes       walks straight in and swings first
##   ren          lives in Ren
##   parries      parries her blows (a guard raised on time)
##   turtles      hides behind a held guard for long stretches
##   repeats      throws the same move again and again (readable: parry it)
##   whiffs       swings heavies and kicks into the air
##   rhythm       blows come on an even beat (a parry can be timed into it)
##   feints       blows started and broken off before they land
## Ranged reaches of HatsuParts.Reach (the rest by id).
const R := HatsuParts.Reach

var bout_time := 0.0
var ren_time := 0.0
var kite_time := 0.0
var strikes := 0
## Blows of theirs followed by a guard / by none (only those it could punish).
var guarded_after := 0
var bare_after := 0
var ko_tells := 0
var in_uses := 0
var gyo_uses := 0
var rushes := 0
## Their Hatsu moves by reach.
var hatsu_by_reach := {}
## Her own line: caught them / they guarded it / they stepped off it.
var line_caught := 0
var line_guarded := 0
var line_dodged := 0
var cocoon_hits := 0
## Her blows they guarded / that landed clean.
var her_guarded := 0
var her_clean := 0
## She hid her Ryu with In this bout.
var she_used_in := false
## Their parries of her blows, her parries of theirs, seconds they spent
## behind a held guard, their whiffed big blows, her grabs that threw them.
var parried_her := 0
var she_parried := 0
var turtle_time := 0.0
var whiffs := 0
var throws := 0
## Their last move ids (newest last) and how many in a row repeat.
var _last_moves: Array[StringName] = []
var repeats := 0
## When their last blows started (bout seconds, newest last), and the blows
## they began and broke off (feints) and how many of those it bit on.
var _starts: Array[float] = []
var feints := 0
var bitten := 0
## Her blows that landed in their whiff's recovery (punished), their blows
## that landed in her own heavy's recovery, her casts under In and how many
## of those went unseen (no Gyo through it), times she ran winded.
var punished := 0
var punished_her := 0
var hidden_casts := 0
var hidden_missed := 0
var winded := 0


func reset() -> void:
	bout_time = 0.0
	ren_time = 0.0
	kite_time = 0.0
	strikes = 0
	guarded_after = 0
	bare_after = 0
	ko_tells = 0
	in_uses = 0
	gyo_uses = 0
	rushes = 0
	hatsu_by_reach = {}
	line_caught = 0
	line_guarded = 0
	line_dodged = 0
	cocoon_hits = 0
	her_guarded = 0
	her_clean = 0
	she_used_in = false
	parried_her = 0
	she_parried = 0
	turtle_time = 0.0
	whiffs = 0
	throws = 0
	_last_moves.clear()
	repeats = 0
	_starts.clear()
	feints = 0
	bitten = 0
	punished = 0
	punished_her = 0
	hidden_casts = 0
	hidden_missed = 0
	winded = 0


## Every frame of the bout: what they are doing right now.
func observe(delta: float, ren: bool, kiting: bool) -> void:
	bout_time += delta
	if ren:
		ren_time += delta
	if kiting:
		kite_time += delta


func strike_started(move_id: StringName = &"", at := -1.0) -> void:
	strikes += 1
	if at >= 0.0:
		_starts.append(at)
		if _starts.size() > 6:
			_starts.pop_front()
	if move_id != &"":
		if not _last_moves.is_empty() and _last_moves[-1] == move_id:
			repeats += 1
		else:
			repeats = maxi(0, repeats - 1)
		_last_moves.append(move_id)
		if _last_moves.size() > 6:
			_last_moves.pop_front()


## They parried one of her blows (`by_them`), or she parried theirs.
func parry_seen(by_them: bool) -> void:
	if by_them:
		parried_her += 1
	else:
		she_parried += 1


## Seconds their guard stayed up without a blow (SparringPartner, per frame).
func turtled(delta: float) -> void:
	turtle_time += delta


func whiff_seen() -> void:
	whiffs += 1


## A blow of theirs began and was broken off before it could land (a feint);
## `bit` if it had committed a defence to it.
func feint_seen(bit: bool) -> void:
	feints += 1
	if bit:
		bitten += 1


## Mean seconds between their last blows (0 with too few to tell), counting
## only gaps of one exchange (a pause of more than 1.6 s starts a new beat).
func beat() -> float:
	var gaps := _gaps()
	if gaps.size() < 3:
		return 0.0
	var total := 0.0
	for g in gaps:
		total += g
	return total / gaps.size()


func _gaps() -> Array[float]:
	var out: Array[float] = []
	for i in range(1, _starts.size()):
		var g := _starts[i] - _starts[i - 1]
		if g > 0.05 and g < 1.6:
			out.append(g)
		else:
			out.clear() # A break in the exchange: the beat starts over.
	return out


func throw_landed() -> void:
	throws += 1


## A blow of theirs ended near her: did a guard come up in the beat after?
func after_strike(guarded: bool) -> void:
	if guarded:
		guarded_after += 1
	else:
		bare_after += 1


## A Ko gather she could read (held long enough to see).
func ko_seen() -> void:
	ko_tells += 1


func in_seen() -> void:
	in_uses += 1


func gyo_seen() -> void:
	gyo_uses += 1


func rush_seen() -> void:
	rushes += 1


func hatsu_seen(reach: int) -> void:
	hatsu_by_reach[reach] = int(hatsu_by_reach.get(reach, 0)) + 1


## How her line went: &"caught", &"guarded" or &"dodged".
func line_result(kind: StringName) -> void:
	match kind:
		&"caught": line_caught += 1
		&"guarded": line_guarded += 1
		&"dodged": line_dodged += 1


func her_blow(guarded: bool) -> void:
	if guarded:
		her_guarded += 1
	else:
		her_clean += 1


func _reach_count(reaches: Array) -> int:
	var n := 0
	for r: int in reaches:
		n += int(hatsu_by_reach.get(r, 0))
	return n


## 0..1 how sure it is of habit `id`.
func habit(id: StringName) -> float:
	match id:
		&"drops_guard":
			var n := guarded_after + bare_after
			if n < 3:
				return 0.0
			return clampf((float(bare_after) / n - 0.4) / 0.4, 0.0, 1.0)
		&"ko_tell":
			return clampf(ko_tells / 2.0, 0.0, 1.0)
		&"in_user":
			return clampf(in_uses / 2.0, 0.0, 1.0)
		&"ranged":
			return clampf(_reach_count([R.RANGED]) / 2.0, 0.0, 1.0)
		&"field":
			return clampf(float(_reach_count([R.AREA, R.TRAP])), 0.0, 1.0)
		&"control":
			return clampf(float(_reach_count([R.CONTROL])), 0.0, 1.0)
		&"kites":
			if bout_time < 6.0:
				return 0.0
			return clampf((kite_time / bout_time - 0.25) / 0.25, 0.0, 1.0)
		&"rushes":
			return clampf((rushes - 1) / 3.0, 0.0, 1.0)
		&"ren":
			if bout_time < 6.0:
				return 0.0
			return clampf((ren_time / bout_time - 0.2) / 0.25, 0.0, 1.0)
		&"parries":
			return clampf(parried_her / 2.0, 0.0, 1.0)
		&"turtles":
			if bout_time < 5.0:
				return 0.0
			return clampf((turtle_time / bout_time - 0.15) / 0.2, 0.0, 1.0)
		&"repeats":
			return clampf((repeats - 1) / 3.0, 0.0, 1.0)
		&"whiffs":
			return clampf((whiffs - 1) / 3.0, 0.0, 1.0)
		&"rhythm":
			# Even gaps between blows: the spread against the mean beat.
			var gaps := _gaps()
			if gaps.size() < 3:
				return 0.0
			var mean := beat()
			var spread := 0.0
			for g in gaps:
				spread += absf(g - mean)
			spread /= gaps.size() * maxf(mean, 0.05)
			return clampf((0.22 - spread) / 0.14, 0.0, 1.0)
		&"feints":
			return clampf((feints - 1) / 3.0, 0.0, 1.0)
	return 0.0


## Up to `count` lines for the post-bout card: what it noticed, strongest
## first, the kind ones among them.
func notes(count := 3) -> Array[String]:
	var found: Array = [] # [weight, text]
	var gd := habit(&"drops_guard")
	if gd > 0.0:
		found.append([1.0 + gd + bare_after * 0.1, "Your guard drops after you strike. I was waiting for it."])
	if ko_tells > 0:
		found.append([0.9 + ko_tells * 0.3, "You telegraph your Ko: everything goes to the fist and the rest of you goes bare."])
	if line_caught > 0:
		found.append([0.8 + line_caught * 0.35, "You stand still while I say the name. Move then: the thread goes where you were."])
	if she_used_in and gyo_uses == 0 and bout_time > 8.0:
		found.append([1.1, "You never looked with Gyo. Where my aura sat was right there to read."])
	if in_uses > 0 and gyo_uses >= 0 and habit(&"in_user") > 0.4:
		found.append([0.7 + in_uses * 0.15, "You lean on In. Once I looked with Gyo, it hid nothing."])
	if habit(&"rushes") > 0.3:
		found.append([0.75 + rushes * 0.1, "You walk straight in and swing first. That is what Cocoon waits for."])
	if habit(&"kites") > 0.3:
		found.append([0.7, "You kept your distance. My thread reaches farther than you think."])
	if habit(&"ranged") > 0.4:
		found.append([0.65, "You throw from range a lot, so I stopped standing where you aim."])
	if habit(&"field") > 0.4:
		found.append([0.6, "Your field is strong. I just stayed out of it."])
	if habit(&"control") > 0.4:
		found.append([0.6, "Being steered is horrible. I'll learn to break it."])
	if habit(&"ren") > 0.4:
		found.append([0.55, "You flare Ren a lot. I waited for it to cost you."])
	if habit(&"turtles") > 0.3:
		found.append([0.9 + throws * 0.2, "You hide behind your guard. A guard doesn't stop hands." if throws > 0 else "You hide behind your guard. It wears, you know."])
	if habit(&"whiffs") > 0.3:
		found.append([0.8 + whiffs * 0.1, "Your big swings miss and leave you open. I was there each time."])
	if habit(&"rhythm") > 0.5 and she_parried > 0:
		found.append([0.9 + she_parried * 0.15, "Your blows come on the same beat. I parried the next one before you threw it."])
	if bitten > 0:
		found.append([0.75 + bitten * 0.2, "You fooled my guard with a feint. I believe what I see; that's how you beat me."])
	if habit(&"repeats") > 0.5 and she_parried > 0:
		found.append([0.85 + she_parried * 0.15, "You throw the same blow again and again. That's how I parried it."])
	# The kind ones.
	if parried_her > 0:
		found.append([0.85 + parried_her * 0.2, "You parried me. My arm went numb to the shoulder." if parried_her == 1 else "You kept parrying me. Clean timing."])
	if line_guarded > 0:
		found.append([0.85 + line_guarded * 0.2, "You met my thread with your forearms. Good Ryu: it barely held."])
	if line_dodged > 0:
		found.append([0.7 + line_dodged * 0.2, "You stepped off my line. Quick feet."])
	if her_guarded >= 3 and her_guarded > her_clean:
		found.append([0.8, "You read my tells and guarded in time."])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[String] = []
	for entry: Array in found:
		if out.size() >= count:
			break
		out.append(entry[1])
	if out.is_empty():
		out.append("A clean bout. Same time tomorrow?")
	return out
