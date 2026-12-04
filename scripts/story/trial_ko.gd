class_name StoryTrialKo
extends RefCounted
## Ko: a standing stone on the dojo mat, hard as an adept's guard. Ordinary
## blows barely mark it and chipping at it never breaks it: only one blow with
## everything in the fist does (BreakingSlab.BREAK_DAMAGE). While the
## apprentice gathers Ko the rest of their body is all but bare, and Tsumugi,
## standing off to the side, puts a light jab into whatever is thinnest. The
## lesson is the price as much as the power: gather quickly, strike, and take
## the hit if it comes. The stone broken in one blow passes.
##
## Ko isn't learned yet, so the trial reads the Ko key itself (lesson input);
## the charge builds at a novice's rate and spills.

const T := NenProgress.Technique
const R := AuraFlow.Region
const Move := OpponentBrain.Move

const STONE_AT := Vector3(12.35, 0, 13.4)
## The stone faces east (+X), toward where the apprentice stands.
const STONE_YAW := PI * 0.5
const PLAYER_SPOT := Vector3(13.2, 0, 13.4)
const PARTNER_SPOT := Vector3(13.55, 0, 12.0)
const MENTOR_SPOT := Vector3(12.9, 0, 15.1)
## Ko charge at which Tsumugi starts her jab, and its tell (s).
const JAB_AT := 0.12
const JAB_TELL := 0.55
## Below this health share Oboro calls a pause and lets the apprentice recover.
const REST_BELOW := 0.35

var d: StoryDirector
var partner: SparringPartner
var stone: BreakingSlab
## Blows on the stone, hits taken while gathering, and the best blow so far.
var blows := 0
var hits_taken := 0
var best := 0.0
var broken := false
var _jabbed := false
var _jab_wait := -1.0
var _said_bare := false
var _last_charge := 0.0


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	var player := d.player
	var mentor := d.mentor
	var nen := d.nen
	partner = d.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	stone = BreakingSlab.new()
	stone.name = "KoStone"
	d.get_tree().current_scene.add_child(stone)
	stone.global_transform = Transform3D(Basis(Vector3.UP, STONE_YAW), STONE_AT)
	stone.struck.connect(_on_stone)
	if d.resumed():
		mentor.place(MENTOR_SPOT, PI)
		if partner:
			partner.reset_to(PARTNER_SPOT, 0.0)
	else:
		mentor.gesture("talk")
		await d.say("Ko. Of course you want Ko. Everybody wants Ko. Come to the stone on the mat.")
		mentor.gesture("")
		mentor.walk_to(d._route(mentor.global_position, MENTOR_SPOT))
		if partner:
			partner.walk_to(PARTNER_SPOT)
	d.ui.objective = "Stand before the stone"
	d.ui.marker = PLAYER_SPOT + Vector3.UP * 0.3
	await d.until(func() -> bool: return not mentor.is_walking() and (partner == null or not partner.is_walking()), 40.0)
	mentor.face_point(PLAYER_SPOT)
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, PLAYER_SPOT) < 1.0, 600.0)
	d.ui.objective = ""
	d.ui.marker = null
	d.lock_player()
	d.face_player_toward(STONE_AT + Vector3.UP)
	if partner:
		partner.begin_drill(player, PARTNER_SPOT, 1.5)
	d.frame_between(player.global_position, STONE_AT, -58.0, -8.0, 3.2, 1.3)
	mentor.gesture("talk")
	await d.say("Ten, Zetsu, Ren and Gyo, all at once. Zetsu everywhere but one fist. Ren pouring into that fist. Gyo to hold it exactly where it will land. That's Ko.")
	await d.say("Everything in one place is nothing anywhere else. Gathering it, the rest of you is as good as bare. Anyone who hits you then is hitting someone in Zetsu.")
	if partner:
		await d.say("Which is where I come in. Sorry in advance.", SparringPartner.NAME, SparringPartner.KANJI)
	await d.say("Hold {ko} to gather it into your right fist, then {attack}. Break the stone. In one blow: I'm not going to stand here and watch you chip at it.")
	mentor.gesture("behind")
	# The camera is the apprentice's again: they aim with it.
	d.release_camera()
	d.unlock_player()
	d.lesson_input = true
	d.ui.prompt("hold {ko} to gather Ko  ·  {attack} to strike")
	var tree := d.get_tree()
	var rested := 0
	while not broken:
		await tree.process_frame
		var delta := d.get_process_delta_time()
		_read_ko()
		_drive_partner(delta)
		if player.combat.health < player.combat.max_health * REST_BELOW:
			rested += 1
			await _rest(rested)
	d.ui.prompt("")
	nen.flow.ko_held = false
	d.lesson_input = false
	if partner:
		partner.end_drill()
	print("[story] ko trial: broke the stone on blow %d (best %.1f, hit %d times gathering)" % [blows, best, hits_taken])
	await d.wait(1.0)
	d.lock_player()
	mentor.face_point(player.global_position)
	Progress.data.unlock(T.KO)
	Progress.data.train(T.KO, NenProgress.Quality.OUTPUT, 0.9, 20.0)
	player.combat.health = player.combat.max_health
	await d.await_unlock_moment()
	mentor.gesture("talk")
	mentor.nod("agree")
	await d.say("There. Now you know what it costs, too. Use it rarely, and never where someone with Gyo can watch you gather it.")
	mentor.gesture("behind")
	d.release_camera()
	d.free_player()
	d.remove_meta("lesson")
	_clear_later()


## The rubble settles and sinks, then the stone goes with it (not awaited:
## Oboro is free to talk again meanwhile).
func _clear_later() -> void:
	await d.get_tree().create_timer(BreakingSlab.RUBBLE_LIFE + 1.5).timeout
	if is_instance_valid(stone):
		stone.queue_free()


## The Ko key, read by the trial until Ko is learned.
func _read_ko() -> void:
	var flow := d.nen.flow
	var usable := d.nen.techniques_available
	flow.ko_held = Input.is_action_pressed("ko") and usable
	if Input.is_action_just_pressed("ko") and not usable:
		d.bark("Ten first. You can't gather what you haven't got.", 1.8)


## Tsumugi watches the gather and, a beat into it, jabs at the thinnest spot.
func _drive_partner(delta: float) -> void:
	if partner == null:
		return
	var charge := d.nen.flow.ko_charge
	if charge <= 0.01 and _last_charge > 0.01:
		# The Ko is spent or let go: she resets for the next one.
		_jabbed = false
		_jab_wait = -1.0
	_last_charge = charge
	if _jabbed or charge < JAB_AT or partner.act != SparringPartner.Act.NONE:
		return
	if _jab_wait < 0.0:
		_jab_wait = randf_range(0.05, 0.3)
		return
	_jab_wait -= delta
	if _jab_wait > 0.0:
		return
	_jabbed = true
	var flow := d.nen.flow
	var zone := R.TORSO if flow.density(R.TORSO) <= flow.density(R.HEAD) else R.HEAD
	if not partner.strike_resolved.is_connected(_on_partner_blow):
		partner.strike_resolved.connect(_on_partner_blow)
	partner.throw(Move.JAB, zone, JAB_TELL)


func _on_partner_blow(result: DamageModel.Result, _target: int, _move: int) -> void:
	if result == null:
		return
	hits_taken += 1
	if not _said_bare:
		_said_bare = true
		d.bark("Felt that? Everything that isn't the fist is bare. Gather faster, or don't gather at all.", 3.2)


func _on_stone(result: DamageModel.Result, broke: bool) -> void:
	blows += 1
	best = maxf(best, result.damage)
	print("[story] ko stone: %.1f damage (ratio %.2f)%s" % [result.damage, result.ratio, " BROKE" if broke else ""])
	if broke:
		broken = true
		return
	if result.damage >= BreakingSlab.CRACK_DAMAGE:
		d.bark("Cracked. Cracked isn't broken. More in the fist.", 2.2)
	elif stone.last_ko <= 0.0:
		d.bark("With your fist, not your knuckles. {ko} first.", 2.2)
	else:
		d.bark("You let it go before it got there. Hold it longer.", 2.2)


## A pause when the apprentice is hurt: Oboro stops Tsumugi and waits.
func _rest(times: int) -> void:
	d.nen.flow.ko_held = false
	d.lock_player()
	d.mentor.gesture("talk")
	if times == 1:
		await d.say("Stop. Breathe. You're gathering slower than she's hitting. Faster, or accept the hit and finish the strike anyway.")
	else:
		await d.say("Again, stop. Breathe.")
	d.mentor.gesture("behind")
	var player := d.player
	var waited := 0.0
	while player.combat.health < player.combat.max_health * 0.95 and waited < 2.5:
		await d.get_tree().process_frame
		var delta := d.get_process_delta_time()
		waited += delta
		player.combat.health = minf(player.combat.max_health, player.combat.health + player.combat.max_health * 0.4 * delta)
	player.combat.health = player.combat.max_health
	d.unlock_player()
	d.ui.prompt("hold {ko} to gather Ko  ·  {attack} to strike")
