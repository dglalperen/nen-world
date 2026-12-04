class_name StoryChapterGraduation
extends RefCounted
## The capstone of the apprenticeship (StoryDirector.Beat.GRADUATION). Opens
## when the last trial is passed, or when the apprentice asks Oboro "Am I
## ready?" with every technique learned and a Hatsu sealed.
##
##   NIGHT   by the meditation stone after dark: Oboro sits facing the pass
##           and tells a little of their own past; Tsumugi comes to watch.
##           Once (GraduationRecord.night_seen); a retry goes straight to the bout.
##   BOUT    the next day before sunset, on the meadow where they met: Oboro
##           fights for real (MentorFighter, MentorProfile, OboroHatsu). Set
##           pieces stage the phase changes: the frame swung wide, the light
##           going to dusk (WorldTime), a gust through the arena (DuskGust).
##   AFTER   won: the bow, Oboro's cord tied on (GraduationCord), the credits
##           card (GraduationCredits); the valley stays open. Lost: Oboro's
##           advice, built from what happened (GraduationRecord.Watch, like Tsumugi's
##           notebook), and the bout can be asked for again at will.
##
## GraduationRecord keeps the chapter between runs (in the story save) and feeds the
## journal's Graduation spread (GraduationJournalPage).

const T := NenProgress.Technique
const BoutPhase := MentorProfile.Phase

## The meadow of the first meeting (StoryDirector.MEADOW_*), and where
## Tsumugi watches from.
const ARENA_OBORO := Vector3(15.0, 0, 19.4)
const ARENA_PLAYER := Vector3(15.0, 0, 23.4)
const WATCH_SPOT := Vector3(19.6, 0, 21.6)
## The night: where Tsumugi waits on the trail, and where she comes to stand.
const NIGHT_TSUMUGI_FROM := Vector3(-19.5, 0, 15.6)
const NIGHT_TSUMUGI_AT := Vector3(-23.2, 0, 14.6)
## Hours: the night by the stone; the bout from late afternoon into sunset.
const NIGHT_HOUR := 21.6
const BOUT_HOUR := 16.6
const VEIL_HOUR := 17.05
const LAST_HOUR := 17.45
## Player health share under which Oboro steps in (the fighter's own stop).
const KO_COUNTS := MentorFighter.KO_COUNTS


## The chapter's record and one bout's watch: GraduationRecord (and .Watch).

var d: StoryDirector
var player: Player
var mentor: StoryMentor
var partner: SparringPartner
var fighter: MentorFighter
var record: GraduationRecord
var watch: GraduationRecord.Watch
## True for a bout after the graduation was won (no stakes, no ceremony).
var rematch := false
## The bout's outcome ("yielded" = Oboro bowed, "stopped", "abandoned").
var outcome := ""
var _partner_home := Vector3.ZERO
var _partner_yaw := 0.0
var _staging := false
var _ko_pending := false
var _ko_hits_before := 0
var _stopped := false


# --- Entry points (from the trials menu) ------------------------------------------------

## The trials menu's first line once every technique is learned.
static func menu_label(r: GraduationRecord) -> String:
	return GraduationRecord.menu_label(r)


## Oboro's answer to "Am I ready?" (true: the chapter starts).
static func answer_ready(dir: StoryDirector) -> bool:
	var r := dir.chapter
	dir.mentor.face_point(dir.player.global_position)
	dir.mentor.gesture("talk")
	if r.graduated:
		await dir.say("For its own sake? Ha. Good answer. Same meadow. I won't hold back, and you won't get another cord.")
		return true
	if r.attempts > 0:
		await dir.say("Again? Good. Losing to me is the cheapest lesson in the valley.")
		var go := await dir.ask("Now?", ["Now.", "Not yet."])
		if go == 1:
			await dir.say("Then rest first. I'll be here.")
			return false
		return true
	await dir.say("Ready. Hm. You've learned everything I set out for you. Learning it and owning it aren't the same.")
	var pick := await dir.ask("There's one more thing, and it isn't a trial. Do you want it?", ["I'm ready.", "Not yet."])
	if pick == 1:
		await dir.say("Good. Wanting to wait is a kind of ready too. Ask me again.")
		return false
	await dir.say("Then come to the stone by the pond tonight, after dark. Not to train. To sit.")
	return true


## Said as the last trial is passed: the chapter follows straight on.
static func after_last_trial(dir: StoryDirector) -> void:
	dir.mentor.face_point(dir.player.global_position)
	dir.mentor.gesture("talk")
	await dir.say("...That was the last of them. Everything I set out to teach you, you've done once.")
	await dir.say("Tonight, come to the stone by the pond, after dark. There's something I want to tell you before tomorrow.")


# --- The chapter -------------------------------------------------------------------------

func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	player = d.player
	mentor = d.mentor
	record = d.chapter
	rematch = record.graduated
	partner = d.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner:
		_partner_home = partner.home
		_partner_yaw = partner.home_yaw
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	d.story_stopped.connect(_on_story_stopped, CONNECT_ONE_SHOT)
	if not record.night_seen and not rematch:
		await _night()
		record.night_seen = true
		d.save_story()
	await _bout()
	if _stopped:
		return
	if outcome == "yielded":
		if rematch:
			await _rematch_won()
		else:
			await _graduation()
	elif outcome == "abandoned":
		await _walked_away()
	else:
		await _advice()
	if d.story_stopped.is_connected(_on_story_stopped):
		d.story_stopped.disconnect(_on_story_stopped)
	_finish()


## The story was stopped mid-chapter (free training): the fighter went with
## the props (the director parks Oboro's own body); Tsumugi and the light
## come back here.
func _on_story_stopped() -> void:
	_stopped = true
	outcome = "stopped" if outcome.is_empty() else outcome
	if is_instance_valid(fighter):
		_connect_bout(false)
		_fighter_notes = []
	fighter = null
	if partner and is_instance_valid(partner):
		partner.home = _partner_home
		partner.home_yaw = _partner_yaw
		if not partner.in_bout:
			partner.reset_to(_partner_home, _partner_yaw)
	if not Progress.autotest:
		WorldTime.release()


## Puts everything back: Oboro's own body, Tsumugi home, the light, the player.
func _finish() -> void:
	if is_instance_valid(fighter):
		_swap_to_mentor()
	# Back to where the apprentice finds him between trials.
	mentor.look_target = null
	mentor.gesture("behind")
	if StoryDirector._flat_distance(mentor.global_position, StoryDirector.GYO_MENTOR) > 1.0:
		mentor.walk_to([StoryDirector.GYO_MENTOR])
	if partner:
		partner.home = _partner_home
		partner.home_yaw = _partner_yaw
		if not partner.in_bout:
			partner.walk_to(_partner_home)
	d.ui.cinematic_target = 0.0
	d.ui.vignette_target = 0.0
	d.ui.objective = ""
	d.ui.marker = null
	d.release_camera()
	d.free_player()
	if not Progress.autotest:
		WorldTime.release()
	if d.has_meta("lesson"):
		d.remove_meta("lesson")
	d.save_story()


# --- NIGHT ------------------------------------------------------------------------------

func _night() -> void:
	var stone := TrainingSpots.get_spot(TrainingSpots.KIND_MEDITATION)
	var seat := stone.seat() if stone else Transform3D(Basis.IDENTITY, WorldSites.MEDITATION + Vector3.UP * 0.32)
	var ahead := seat.basis.z.normalized()
	var side := ahead.cross(Vector3.UP).normalized()
	# Dark comes down; Oboro goes ahead to the stone.
	d.lock_player()
	d.ui.fade_speed = 1.2
	d.ui.fade_target = 1.0
	await d.wait(1.2)
	WorldTime.hold(NIGHT_HOUR, 0.0)
	mentor.place(seat.origin, atan2(ahead.x, ahead.z))
	mentor.gesture("seiza")
	mentor.look_target = null
	if partner:
		_park_partner(NIGHT_TSUMUGI_FROM, atan2(-ahead.x, -ahead.z))
	await d.wait(0.6)
	d.ui.fade_target = 0.0
	d.ui.title_card("That night", "the stone by the pond")
	d.unlock_player()
	d.ui.objective = "Meet Oboro at the meditation stone"
	d.ui.marker = WorldSites.MEDITATION + Vector3.UP * 1.6
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, WorldSites.MEDITATION) < 4.2, 900.0)
	d.ui.objective = ""
	d.ui.marker = null
	# Sat down beside them, both facing the pass.
	d.lock_player()
	d.ui.fade_speed = 2.0
	d.ui.fade_target = 1.0
	await d.wait(0.6)
	var sit := Vector3(seat.origin.x, 0.0, seat.origin.z) + side * 1.25 + ahead * 0.35
	player.teleport(sit, atan2(ahead.x, ahead.z))
	d.face_player_toward(sit + ahead * 5.0)
	d.set_body("seiza", 1.0)
	d.ui.cinematic_target = 1.0
	d.frame_between(player.global_position, mentor.global_position + ahead * 2.0, 125.0, -6.0, 3.3, 1.0)
	d.ui.fade_target = 0.0
	MusicDirector.duck(-10.0, 30.0)
	await d.wait(1.6)
	await d.say("You found it in the dark. Sit. No, you're already sitting. Good.")
	await d.say("This stone faces the pass because the sun goes down through it. I used to sit here every evening and watch it, waiting for someone to come back over.")
	mentor.look_target = player
	await d.say("When I was about your age there were two of us under one teacher. I was the slow one. My friend could do anything the first time he tried it.")
	await d.say("He wanted an ability nobody would ever forget. He bound it with a vow he couldn't keep, and when the vow broke it took most of his nodes with it.")
	await d.say("He walked out over that pass the next morning. I've never heard from him since.")
	var asked := await d.ask("...", ["Is that why you teach?", "Say nothing. Sit with it."])
	if asked == 0:
		await d.say("Partly. Mostly I teach because someone sat me on this stone once and asked me where the moon was.")
	else:
		await d.say("Hm. Thank you.")
	await d.say("I built my own ability small after that. Something I could keep using for thirty years. That's all a Hatsu needs to be.")
	if partner:
		partner.walk_to(NIGHT_TSUMUGI_AT)
		await d.until(func() -> bool: return not partner.is_walking(), 8.0)
		_park_partner(NIGHT_TSUMUGI_AT, _yaw_to(NIGHT_TSUMUGI_AT, mentor.global_position))
		d.frame_between(player.global_position, NIGHT_TSUMUGI_AT, -55.0, -8.0, 5.0, 1.0)
		await d.say("...You never told me that. Six years, and you never told me that.", SparringPartner.NAME, SparringPartner.KANJI)
		await d.say("You never sat here at night.")
		await d.say("I'm coming to watch tomorrow. Somebody has to carry you home after.", SparringPartner.NAME, SparringPartner.KANJI)
	d.frame_between(player.global_position, mentor.global_position + ahead * 2.0, 125.0, -6.0, 3.3, 1.0)
	await d.say("Tomorrow, before the sun goes down. The meadow where we met. I'll fight you properly: no lessons, no pulling punches.")
	await d.say("Now go and sleep. That's an instruction.")
	record.add("月", "The stone by the pond", "Oboro told of a friend from their own apprenticeship who bound his Hatsu with a vow he couldn't keep, and walked out over the pass. \"I built mine small after that.\" Tsumugi came to listen.")
	d.set_body("seiza", 0.0)
	d.ui.cinematic_target = 0.0


## Holds Tsumugi still at `at`, facing `yaw` (waiting, not offering a bout).
func _park_partner(at: Vector3, yaw: float) -> void:
	partner.home = at
	partner.home_yaw = yaw
	partner.reset_to(at, yaw)


static func _yaw_to(from: Vector3, to: Vector3) -> float:
	var v := to - from
	return atan2(v.x, v.z)


# --- BOUT -------------------------------------------------------------------------------

func _bout() -> void:
	record.attempts += 1
	d.save_story()
	watch = GraduationRecord.Watch.new()
	outcome = ""
	# The next day, late: the meadow, Tsumugi at the side.
	d.lock_player()
	d.ui.fade_speed = 1.0
	d.ui.fade_target = 1.0
	await d.wait(1.3)
	WorldTime.hold(BOUT_HOUR, 0.0)
	_swap_to_fighter()
	player.teleport(ARENA_PLAYER, PI)
	player.combat.health = player.combat.max_health
	player.nen.aura.reserve = player.nen.aura.stats.reserve_max
	if partner:
		_park_partner(WATCH_SPOT, _yaw_to(WATCH_SPOT, (ARENA_OBORO + ARENA_PLAYER) * 0.5))
	d.face_player_toward(ARENA_OBORO)
	d.ui.cinematic_target = 1.0
	d.frame_between(player.global_position, fighter.global_position, 32.0, -5.0, 4.4, 1.4)
	await d.wait(0.6)
	d.ui.fade_target = 0.0
	if not rematch and record.attempts == 1:
		d.ui.title_card("The next day", "before sunset")
	await d.wait(1.4)
	if rematch:
		await d.say("For its own sake, then. Bow.")
	elif record.attempts == 1:
		await d.say("Same spot as the first day. You came straight at me then, too.")
		await d.say("Everything you've learned, against everything I have. If you land a Ko on me, you're done here. If you can't, I'll tell you why.")
	else:
		await d.say("Again. I'll start the same way. Let's see what you did with what I told you.")
	if partner and record.attempts == 1 and not rematch:
		await d.say("Don't die! ...Or do. I brought tea either way.", SparringPartner.NAME, SparringPartner.KANJI)
	d.ui.cinematic_target = 0.0
	d.release_camera()
	d.unlock_player()
	_connect_bout(true)
	d.ui.objective = "Fight Oboro: everything you've learned"
	fighter.start_bout(player)
	_watch_loop()
	# Its own wait (not d.until): a story stopped mid-bout ends it here
	# instead of parking the chapter for good (_on_story_stopped).
	while outcome.is_empty():
		await d.get_tree().process_frame
	if _stopped:
		return
	_connect_bout(false)
	d.ui.objective = ""
	watch.outcome = outcome
	watch.wells_set = fighter.wells_set
	watch.exchanges = fighter.exchanges
	print("[story] graduation bout: %s | phase %s, wells %d/%d, Ko %d tried %d missed %d landed" % [outcome,
		MentorProfile.PHASE_NAMES[watch.phase_reached], watch.wells_sprung, watch.wells_set,
		watch.ko_attempts, watch.ko_whiffs, watch.ko_landed])
	await d.wait(2.4)


func _connect_bout(on: bool) -> void:
	var pairs := [
		[fighter.bout_ended, _on_bout_ended], [fighter.phase_changed, _on_phase_changed],
		[fighter.ko_landed, _on_ko_landed], [player.combat.hurt, _on_hurt],
		[player.combat.strike_started, _on_player_strike], [fighter.hatsu.contact_made, _on_oboro_contact],
	]
	for pair: Array in pairs:
		var sig: Signal = pair[0]
		var call: Callable = pair[1]
		if on and not sig.is_connected(call):
			sig.connect(call)
		elif not on and sig.is_connected(call):
			sig.disconnect(call)


func _on_bout_ended(result: String) -> void:
	outcome = result


## Every frame of the bout: what the apprentice is doing (for the advice).
func _watch_loop() -> void:
	var tree := d.get_tree()
	while outcome.is_empty() and is_instance_valid(fighter):
		await tree.process_frame
		if not outcome.is_empty() or not is_instance_valid(fighter):
			return
		var delta := d.get_process_delta_time()
		var p := fighter.bout_phase
		watch.phase_reached = maxi(watch.phase_reached, p) as MentorProfile.Phase
		watch.time_in[p] += delta
		if player.nen.ken_active:
			watch.ken_time += delta
		if player.combat.guarding:
			watch.guard_time += delta
		if p == BoutPhase.VEIL and player.nen.flow.gyo_strength > 0.3:
			watch.gyo_time_veil += delta
		# A Ko let go: did it land?
		if _ko_pending and not player.combat.striking:
			_ko_pending = false
			if fighter.ko_hits == _ko_hits_before and fighter.phase == SparringPartner.Phase.FIGHTING:
				watch.ko_whiffs += 1
				if fighter.bout_phase == BoutPhase.LAST:
					fighter.punish()
					fighter.barks.say(&"counter_ko", true)


func _on_hurt(result: DamageModel.Result) -> void:
	if not is_instance_valid(fighter) or fighter.phase != SparringPartner.Phase.FIGHTING:
		return
	var p := fighter.bout_phase
	watch.hits_taken[p] += 1
	if result and result.blocked:
		watch.hits_guarded[p] += 1
	if player.nen.flow.ko_charge > 0.1:
		watch.hit_gathering += 1


func _on_player_strike(move: StrikeMove) -> void:
	if move.kind != StrikeMove.Kind.KO:
		return
	watch.ko_attempts += 1
	_ko_pending = true
	_ko_hits_before = fighter.ko_hits


func _on_oboro_contact(contact: HatsuContact, index: int) -> void:
	if contact == null or contact.target != player or not contact.first:
		return
	match fighter.hatsu.id_at(index):
		OboroHatsu.WELL: watch.wells_sprung += 1
		OboroHatsu.LANTERN: watch.lantern_caught += 1


func _on_ko_landed(_charge: float) -> void:
	watch.ko_landed += 1
	watch.ko_attempts = maxi(watch.ko_attempts, watch.ko_landed + watch.ko_whiffs)
	_ko_pending = false
	_ko_ending()


## The Ko that ends it: the world goes still for a breath, then Oboro bows.
func _ko_ending() -> void:
	_staging = true
	fighter.hold_still(true)
	d.lock_player()
	d.ui.flash(0.9)
	d.ui.vignette_target = 0.45
	player.camera_rig.add_trauma(0.7)
	player.camera_rig.kick_fov(10.0)
	StorySounds.play(&"boom", -2.0)
	d.grass_burst(fighter.global_position, 0.9)
	fighter.aura_view.burst(0.9)
	d.frame_between(player.global_position, fighter.global_position, 70.0, -4.0, 3.6, 1.3)
	await d.wait(1.6)
	d.ui.vignette_target = 0.0
	fighter.concede()
	await d.wait(0.4)
	d.unlock_player()
	_staging = false


## The phase changes, staged: the bout holds still, the frame swings wide,
## the light moves toward sunset, the wind comes through.
func _on_phase_changed(p: int) -> void:
	if _staging or not outcome.is_empty():
		return
	_staging = true
	fighter.hold_still(true)
	d.lock_player()
	d.face_player_toward(fighter.global_position)
	var mid := (player.global_position + fighter.global_position) * 0.5
	var across := fighter.global_position - player.global_position
	across.y = 0.0
	match p:
		BoutPhase.VEIL:
			fighter.hud.banner("隠", "In")
			WorldTime.hold(VEIL_HOUR, 4.0)
			DuskGust.blow(d, mid, across.cross(Vector3.UP), 4.5, 0.8)
			d.ui.cinematic_target = 1.0
			d.frame_between(player.global_position, fighter.global_position, 95.0, -10.0, 5.6, 1.3)
			await d.wait(0.8)
			await d.say("Good. You can stand in front of me. Now let's see if you can see me.")
			await d.say("From here on everything I do is hidden. If you want to know where it is, look properly.")
			d.ui.objective = "Oboro hides everything: look with Gyo"
		BoutPhase.LAST:
			fighter.hud.banner("一合", "one exchange")
			WorldTime.hold(LAST_HOUR, 4.0)
			DuskGust.blow(d, mid, -across.cross(Vector3.UP), 5.0, 1.25)
			d.ui.cinematic_target = 1.0
			d.ui.vignette_target = 0.3
			d.frame_between(player.global_position, fighter.global_position, -38.0, -3.0, 6.2, 1.2)
			await d.wait(1.0)
			await d.say("Enough testing. The sun's in the pass. One exchange.")
			await d.say("Everything into one fist, and land it. I'll do the same. Don't watch my lantern.")
			d.ui.objective = "One exchange: land a Ko on Oboro"
	d.ui.cinematic_target = 0.0
	d.ui.vignette_target = 0.0
	d.release_camera()
	d.unlock_player()
	fighter.hold_still(false)
	if p == BoutPhase.LAST and outcome.is_empty():
		fighter.begin_exchange()
	_staging = false


# --- AFTER ------------------------------------------------------------------------------

func _graduation() -> void:
	record.wins += 1
	record.graduated = true
	d.lock_player()
	await d.until(func() -> bool: return not _staging, 6.0)
	d.ui.fade_speed = 2.0
	d.ui.fade_target = 1.0
	await d.wait(0.6)
	_swap_to_mentor()
	mentor.gesture("behind")
	if partner:
		_park_partner(fighter_spot_side(), _yaw_to(fighter_spot_side(), player.global_position))
	d.face_player_toward(mentor.global_position)
	d.ui.cinematic_target = 1.0
	d.frame_between(player.global_position, mentor.global_position, 26.0, -4.0, 3.0, 1.45)
	d.ui.fade_target = 0.0
	await d.wait(0.8)
	await d.say("...There. That's the one.")
	if partner:
		await d.say("You did it! You actually hit Oboro! Nobody hits Oboro!", SparringPartner.NAME, SparringPartner.KANJI)
		await d.say("You hit me in March.")
		await d.say("That was an accident and you know it.", SparringPartner.NAME, SparringPartner.KANJI)
	mentor.gesture("talk")
	await d.say("Hold out your left hand.")
	mentor.gesture("palm")
	mentor.palm_reach = 0.6
	await d.wait(0.9)
	GraduationCord.attach(player)
	d.ui.flash(0.4)
	StorySounds.play(&"bell_small", -6.0)
	d.frame_between(player.global_position, mentor.global_position, 70.0, -18.0, 1.9, 1.0)
	await d.wait(1.2)
	mentor.palm_reach = 0.0
	mentor.gesture("talk")
	await d.say("My teacher tied that on me on this same meadow. Now it's yours. Don't make it mean anything. Just wear it.")
	await d.say("I have nothing left to teach you that the valley won't teach better. Stay as long as you like. Go when you want.")
	mentor.gesture("bow")
	await d.wait(1.4)
	mentor.gesture("behind")
	record.add("卒", "Graduation", "Landed a Ko on Oboro in the last exchange, with the sun in the pass. Oboro tied their teacher's cord round your left wrist: \"Don't make it mean anything. Just wear it.\"")
	d.save_story()
	# The credits card, then the valley again.
	var credits := GraduationCredits.roll(d, AppearanceStore.current().name, d.pace)
	await credits.finished
	d.ui.cinematic_target = 0.0
	d.ui.title_card("The valley stays open", "train · wander · bow in with whoever walks through")


## Where Tsumugi comes to stand after the bout (beside Oboro).
func fighter_spot_side() -> Vector3:
	var at := mentor.global_position if mentor else ARENA_OBORO
	return at + Vector3(2.2, 0, 1.4)


func _rematch_won() -> void:
	record.wins += 1
	d.lock_player()
	await d.until(func() -> bool: return not _staging, 6.0)
	_swap_to_mentor()
	d.face_player_toward(mentor.global_position)
	mentor.gesture("talk")
	await d.say("Still yours. Good. Next time I'll bring something new.")
	record.add("勝", "A bout for its own sake", "Beat Oboro again on the meadow.")


func _advice() -> void:
	record.losses += 1
	d.lock_player()
	await d.wait(0.6)
	_swap_to_mentor()
	mentor.face_point(player.global_position)
	d.face_player_toward(mentor.global_position)
	d.set_body("collapse", 0.6)
	d.ui.cinematic_target = 1.0
	d.frame_between(player.global_position, mentor.global_position, 24.0, -8.0, 3.0, 1.2)
	await d.wait(0.6)
	var lines := watch.advice(fighter_notes())
	record.last_advice = lines
	mentor.gesture("talk")
	await d.say("Sit. Breathe. Then listen.")
	for line in lines:
		await d.say(line)
	if partner and watch.phase_reached >= BoutPhase.VEIL:
		await d.say("You got further than I did my first time. I didn't even see the second part.", SparringPartner.NAME, SparringPartner.KANJI)
	await d.say("Rest. Ask me again whenever you like: I'll be by the dojo, and I'm not going anywhere.")
	mentor.gesture("behind")
	d.set_body("collapse", 0.0)
	var reached: String = ["the first part", "the hidden part", "the last exchange"][watch.phase_reached]
	record.add("敗", "Lost to Oboro (%s)" % reached, " ".join(lines))
	player.combat.health = player.combat.max_health


var _fighter_notes: Array = []


func fighter_notes() -> Array:
	return _fighter_notes


func _walked_away() -> void:
	d.lock_player()
	_swap_to_mentor()
	mentor.gesture("talk")
	await d.say("Walking away is an answer too. Come back when you mean it.")
	record.add("退", "Walked away", "Left the meadow in the middle of the bout.")


# --- Oboro's two bodies --------------------------------------------------------------------

## The teacher's body steps out (parked under the valley), the fighter's in.
func _swap_to_fighter() -> void:
	if not is_instance_valid(fighter):
		fighter = MentorFighter.new()
		fighter.name = "OboroFighter"
		fighter.home = ARENA_OBORO
		fighter.home_yaw = _yaw_to(ARENA_OBORO, ARENA_PLAYER)
		d.add_prop(fighter)
	fighter.place(ARENA_OBORO, _yaw_to(ARENA_OBORO, ARENA_PLAYER))
	mentor.visible = false
	mentor.process_mode = Node.PROCESS_MODE_DISABLED
	mentor.global_position = Vector3(0, -50, 0)


## And back: the teacher stands where the fighter stood.
func _swap_to_mentor() -> void:
	var at := ARENA_OBORO
	var yaw := 0.0
	if is_instance_valid(fighter):
		at = Vector3(fighter.global_position.x, 0.0, fighter.global_position.z)
		yaw = fighter.facing
		_fighter_notes = fighter.notebook.notes(3)
		if fighter.in_bout:
			fighter.reset_to(at, yaw)
		fighter.queue_free()
		fighter = null
	mentor.process_mode = Node.PROCESS_MODE_INHERIT
	mentor.visible = true
	mentor.place(at, yaw)
	mentor.look_target = player
	mentor.face_point(player.global_position)
