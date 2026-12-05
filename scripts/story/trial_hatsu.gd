class_name StoryTrialHatsu
extends RefCounted
## Hatsu: Oboro sits the apprentice down on the dojo mat and talks it through:
## an ability is born of your type and of you; the mind only holds so much;
## a limitation is power, and a vow is power with a price. Then the builder
## (HatsuBuilder) opens and the apprentice writes and seals their own. Hatsu
## is learned with the seal. Then Oboro has them use it once on a training
## dummy and says what he thinks of it: how many moves it has and how many
## categories it draws on, its vows, how far from their type it was built,
## and whether they named it (or kept a preset's name).
##
## rewrite(): once Hatsu is learned, asking Oboro about it again is the only
## way to change it in story mode, and forgetting the old one scars part of
## the memory for good (HatsuBuilder.FORGET_SHARE).

const MENTOR_SEAT := Vector3(11.0, 0, 13.9)
const PLAYER_SEAT := Vector3(11.0, 0, 12.3)
## In front of the middle dummy, facing it, and where Oboro watches from.
const DUMMY := Vector3(13.5, 0, 10.5)
const TEST_SPOT := Vector3(13.5, 0, 13.4)
const MENTOR_WATCH := Vector3(15.9, 0, 13.2)
## Seconds to wait for the ability before Oboro moves things along.
const TEST_PATIENCE := 150.0

var d: StoryDirector
var design: HatsuDesign
## For the scripted test: the builder while it is open.
var builder: HatsuBuilder
var used := false


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	var player := d.player
	var mentor := d.mentor
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	if d.resumed():
		mentor.place(MENTOR_SEAT, PI)
	else:
		mentor.gesture("talk")
		await d.say("Your own ability. Hm. Then we sit down first. Come to the mat.")
		mentor.gesture("")
		mentor.walk_to(d._route(mentor.global_position, MENTOR_SEAT))
	d.ui.objective = "Sit with Oboro on the mat"
	d.ui.marker = PLAYER_SEAT + Vector3.UP * 0.3
	await d.until(func() -> bool: return not mentor.is_walking(), 60.0)
	mentor.face_point(PLAYER_SEAT)
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, PLAYER_SEAT) < 1.3, 600.0)
	d.ui.objective = ""
	d.ui.marker = null
	d.lock_player()
	d.face_player_toward(mentor.global_position)
	mentor.gesture("seiza")
	d.set_body("seiza", 1.0)
	await d.wait(1.6)
	d.frame_between(player.global_position, mentor.global_position, 26.0, -8.0, 2.4, 1.0)
	await _lecture()
	# The builder: the game holds still while it is written.
	mentor.gesture("seiza")
	await d.wait(0.4)
	builder = HatsuBuilder.summon(d.get_tree())
	builder.open(HatsuBuilder.Mode.CREATE)
	await builder.closed
	design = d.nen.design
	var named := builder.named
	builder = null
	print("[story] hatsu sealed: %s" % (design.to_dict() if design else {}))
	Progress.data.unlock(NenProgress.Technique.HATSU)
	Progress.data.train(NenProgress.Technique.HATSU, NenProgress.Quality.OUTPUT, 0.8, 10.0)
	await d.await_unlock_moment()
	mentor.gesture("talk")
	await d.say("There. It's out of your head and in the world. Now it has to work. Up. The dummy.")
	if design and design.is_composed() and design.moves.size() > 1:
		# Direct casting: every move its own key, the Hatsu key the last one again.
		await d.say("Each move answers its own key. %s. No choosing first: press the one you mean. {hatsu} calls the last one again." % _cast_token())
		await d.say("And with your guard up, the same key gives only the tell, no move. A feint. Keep that for someone who reads you.")
	# Stand and use it once on the middle dummy.
	d.set_body("seiza", 0.0)
	mentor.gesture("")
	await d.wait(0.8)
	d.release_camera()
	d.unlock_player()
	mentor.walk_to([MENTOR_WATCH])
	await _test_on_dummy()
	# What Oboro makes of it.
	d.lock_player()
	d.face_player_toward(mentor.global_position)
	await d.until(func() -> bool: return not mentor.is_walking(), 10.0)
	mentor.face_point(player.global_position)
	d.frame_between(player.global_position, mentor.global_position, 24.0, -4.0, 2.7, 1.5)
	mentor.gesture("talk")
	await _react(named)
	d.release_camera()
	d.free_player()
	d.remove_meta("lesson")


func _lecture() -> void:
	var mentor := d.mentor
	var nen := d.nen
	mentor.gesture("talk")
	await d.say("Everything so far, everybody learns. Ten, Zetsu, Ren, Gyo. That's the alphabet. Hatsu is what you write with it.")
	await d.say("It's born of two things. Your type, and you. You're %s. Build near that and it comes easily. Build on the far side of the hexagon and it fights you every day." % _a_type(nen.nen_type))
	await d.say("And your head only holds so much. Every part of an ability takes room. Memory, if you like. Fill it to the brim and there's no room for anything else, ever.")
	await d.say("You build it from pieces. How the aura gets out into the world, what it's like, what it does when it lands, when it goes off. One move, or up to three. Each one takes room.")
	await d.say("Now the part nobody believes. A limitation is power. Tie your ability down — only after a hit, only standing still — and it hits harder for being tied.")
	await d.say("A vow is the same thing with a price on it. You swear it. Break it, and the ability takes what you swore. The heavier the price, the more it gives you.")
	var pick := await d.ask("Questions?", ["No. I'm ready.", "What happens if I get it wrong?", "Why would anyone swear a vow?"])
	match pick:
		1:
			await d.say("Then you live with it. Once it's sealed it's part of you. You can forget it and write another, but forgetting leaves a hole, and the hole stays.")
		2:
			await d.say("Because they want something badly enough to bet themselves on it. Don't swear anything you can't keep. I mean that.")
	mentor.nod("agree")
	await d.say("Take your time. Write it, name it, seal it. Then you'll try it on the dummy, and not before.")


## Waits for the apprentice to use the ability near the dummy (or for Oboro
## to lose patience, or for the design to need what a dummy can't give).
func _test_on_dummy() -> void:
	var player := d.player
	var nen := d.nen
	d.ui.objective = "Use %s on the training dummy" % (design.ability_name if design else "your ability")
	d.ui.marker = DUMMY + Vector3.UP * 2.0
	var needs_blow := _has(&"struck_first") or _has(&"vow_retaliate") or _all_triggers(&"on_hit")
	if needs_blow:
		await d.say("Hm. It only answers a blow, and that dummy has never hit anyone. Show me the form of it, then. Close enough.")
	elif _has(&"after_strike") or _all_triggers(&"after_strike"):
		d.bark("It needs a blow of yours first. Hit the dummy, then call it.", 4.0)
	elif _all_triggers(&"proximity"):
		d.bark("Set it, then walk the dummy into it. Or yourself. It waits for someone close.", 4.0)
	elif _all_triggers(&"charge"):
		d.bark("Hold %s. Gather it. Then let go." % _cast_token(), 4.0)
	elif _has(&"low_aura"):
		d.bark("It only answers when you're running low. Burn some aura first. Ren.", 4.0)
	elif _has(&"chant"):
		d.bark("Say its name, all of it. Hold %s through the chant." % _cast_token(), 4.0)
	var waited := 0.0
	var nagged := false
	while waited < TEST_PATIENCE:
		await d.next_frame()
		waited += d.get_process_delta_time()
		var near := StoryDirector._flat_distance(player.global_position, DUMMY) < 9.0
		d.ui.prompt(_use_prompt() if near else "")
		if near and nen.hatsu and is_instance_valid(nen.hatsu) and nen.hatsu.is_active():
			used = true
			break
		if not nagged and waited > TEST_PATIENCE * 0.45:
			nagged = true
			d.bark("It's yours. Use it. %s." % _cast_token(), 3.0)
	d.ui.prompt("")
	d.ui.objective = ""
	d.ui.marker = null
	if used:
		# Let it play out.
		var held := 0.0
		while held < 3.0 and nen.hatsu and nen.hatsu.is_active():
			await d.next_frame()
			held += d.get_process_delta_time()
		await d.wait(0.8)
	print("[story] hatsu test on the dummy: used=%s" % used)


func _react(named: bool) -> void:
	var mentor := d.mentor
	var nen_type := d.nen.nen_type
	if design == null:
		await d.say("Hm.")
		return
	if not used:
		await d.say("You didn't use it. Fine. Some things are easier to make than to use. That changes with practice.")
	if design.is_composed():
		await _react_composition(nen_type)
	# Its vows.
	var vows: Array[Dictionary] = []
	var limits := 0
	for c in design.conditions:
		if HatsuConditions.is_vow(c.id):
			vows.append(c)
		else:
			limits += 1
	if not vows.is_empty():
		var heaviest := 0
		for v in vows:
			heaviest = maxi(heaviest, int(v.level))
		var price: String = HatsuConditions.level(vows[0].id, heaviest).label
		mentor.nod("headShake")
		if heaviest >= 2:
			await d.say("You swore it away entirely if you break that vow. \"%s.\" Brave. Or stupid. I'll know which in about a week." % price)
		else:
			await d.say("A vow. \"%s\" if you break it. Good. Keep it. Every day, keep it." % price)
	elif limits > 0:
		await d.say("Limits, but no vow. Sensible. You bought strength and didn't bet anything you can't afford.")
	else:
		await d.say("No limits at all. It's honest. It'll also be weak, and you'll feel that in a real fight.")
	# How far from the type it sits (its first move's category for a composed one).
	mentor.gesture("talk")
	match NenType.distance(nen_type, design.category):
		0:
			await d.say("%s, and you're %s. Right where you're strongest. Good." % [NenType.CATEGORY_NAMES[design.category], _a_type(nen_type)])
		1:
			await d.say("%s. One step from your type. It'll cost you a little more memory and come out a little weaker, but it's close enough to grow." % NenType.CATEGORY_NAMES[design.category])
		2:
			await d.say("%s, two steps from what you are. It'll fight you. You'll get six tenths of what someone born to it gets, at best." % NenType.CATEGORY_NAMES[design.category])
		3:
			await d.say("%s. The far side of the hexagon from you. You built it where you're weakest. I hope you had a reason." % NenType.CATEGORY_NAMES[design.category])
	if design.capacity_used(nen_type) > HatsuDesign.CAPACITY * 0.85:
		await d.say("And you've filled your head to the brim with it. There won't be room for a second one. Ever.")
	# Its name.
	var borrowed := false
	for entry in HatsuPresets.all():
		if String(entry.name) == design.ability_name:
			borrowed = true
	if named and borrowed:
		mentor.nod("headShake")
		await d.say("\"%s.\" I've heard that name somewhere. Started from someone else's idea, did you? Fine. Use it long enough and it'll stop being theirs." % design.ability_name)
	elif named:
		mentor.nod("agree")
		await d.say("\"%s.\" You named it. Good. A name is a handle; in a hurry, you'll find it by its name." % design.ability_name)
	else:
		await d.say("You didn't name it. \"%s,\" then: what it is, and nothing more. A thing with no name of its own is slower to come when you call." % design.ability_name)
	mentor.gesture("behind")
	await d.say("Now use it until it bores you. Then use it some more.")


## Story mode's only way to change a sealed ability: Oboro helps the
## apprentice forget it and write another in its place.
func rewrite(director: StoryDirector) -> void:
	d = director
	var mentor := d.mentor
	var nen := d.nen
	if nen.design == null:
		await run(director)
		return
	mentor.gesture("talk")
	await d.say("You want to change it. You can't change it. You can forget it, and write something else in the hole it leaves.")
	var scar := nen.design.capacity_used(nen.nen_type) * HatsuBuilder.FORGET_SHARE
	await d.say("The hole stays. About %d of your memory, gone for good." % ceili(scar))
	var pick := await d.ask("Still want to?", ["Yes. Help me forget it.", "No. I'll keep it."])
	if pick != 0:
		await d.say("Good. Most people who want to change theirs just haven't used it enough.")
		mentor.gesture("behind")
		return
	d.lock_player()
	var before := nen.design
	builder = HatsuBuilder.summon(d.get_tree())
	builder.open(HatsuBuilder.Mode.REWRITE)
	await builder.closed
	builder = null
	d.unlock_player()
	if nen.design != before and nen.design != null:
		design = nen.design
		mentor.nod("agree")
		await d.say("\"%s.\" Then that's what you are now. Don't come back next week wanting the old one." % design.ability_name)
	else:
		await d.say("Kept it after all. Fine.")
	mentor.gesture("behind")


## What Oboro makes of a composed Hatsu: how many moves, how many
## categories it draws on, and whether its moves hang together.
func _react_composition(nen_type: int) -> void:
	var mentor := d.mentor
	var count := design.moves.size()
	var spans := HatsuDraft.categories(design)
	var far := 0
	for c in spans:
		if NenType.distance(nen_type, c) >= 2:
			far += 1
	mentor.gesture("talk")
	match count:
		1:
			await d.say("One move. Good. One thing done well beats three done badly, and you'll never wonder which one to reach for.")
		2:
			await d.say("Two moves. \"%s\" and \"%s\". Make sure they talk to each other, or they'll just be two half-abilities." % [
				HatsuParts.move_name(design.moves[0]), HatsuParts.move_name(design.moves[1])])
		_:
			await d.say("Three moves. Ambitious. Holding three ready at once takes room. Each has its own key, but in a fight you'll have half a second to know which. Practise that.")
	if spans.size() >= 4:
		await d.say("And it draws on %d categories. That's a lot of different muscles. Some of them you were never strong in." % spans.size())
	elif far > 0:
		await d.say("Part of it lives far from your type. That part will always be the weak link. Know which one it is.")
	elif spans.size() == 1:
		await d.say("All of it in one category. Narrow. Narrow is how people get very, very good at something.")
	var marks := false
	var needs_mark := false
	for move in design.moves:
		if HatsuParts.has_effect(move, &"mark"):
			marks = true
		if HatsuParts.carrier_of(move) == &"seeker" or HatsuParts.carrier_of(move) == &"puppet" or HatsuParts.has_effect(move, &"swap"):
			needs_mark = true
	if marks and needs_mark and count > 1:
		mentor.nod("agree")
		await d.say("One move marks, another finds the mark. That's not three tricks, that's one plan. Good.")


## The keys that cast the design's moves, as one key-cap token for the
## dialogue (StoryDialogueBox.expand_tokens shows a token that isn't an
## action as written): "{1/2/3}" on keys, "{D-pad ←+X/Y/B}" on a pad (the
## Hatsu button held, then the face button), "{hatsu}" for a classic
## technique or a single move on a pad. Follows the live bindings.
func _cast_token() -> String:
	var count := design.moves.size() if design and design.is_composed() else 0
	if count <= 0:
		return "{hatsu}"
	var n := clampi(count, 1, 3)
	if Settings.active_device == Settings.Device.CONTROLLER:
		if n == 1:
			return "{hatsu}"
		var faces: Array[String] = []
		for i in n:
			faces.append(Settings.hint(NenController.PAD_CAST_ACTIONS[i]))
		return "{%s+%s}" % [Settings.hint(&"hatsu"), "/".join(faces)]
	var keys: Array[String] = []
	for i in n:
		keys.append(Settings.hint(StringName("hatsu_select_%d" % (i + 1)), str(i + 1)))
	return "{%s}" % "/".join(keys)


## The prompt by the dummy: the moves' own keys, and the Hatsu key for the
## last move again when there are several.
func _use_prompt() -> String:
	var count := design.moves.size() if design and design.is_composed() else 0
	if count > 1:
		return "%s  cast a move  ·  {hatsu}  the last again" % _cast_token()
	return "%s  use it" % _cast_token()


## True if every move of a composed design is set off by `trigger`.
func _all_triggers(trigger: StringName) -> bool:
	if design == null or not design.is_composed():
		return false
	for move in design.moves:
		if HatsuParts.trigger_of(move) != trigger:
			return false
	return true


func _has(id: StringName) -> bool:
	return design != null and design.condition_level(id) >= 0


static func _a_type(nen_type: int) -> String:
	var word: String = NenType.USER_NAMES[nen_type]
	return ("an " if word[0] in "AEIOU" else "a ") + word
