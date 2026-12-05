class_name ChallengeBout
extends Node
## One challenge-board bout, start to debrief (free training only, offline).
## It fetches or makes the fighter (Tsumugi lent at the chosen level, a fixed
## wanderer made for the bout, or Oboro's MentorFighter in free_rematch),
## fades, puts both on the board's marks, applies the modifiers, starts the
## fighter's own bout (start_bout: the bow, the HUD, KnowledgeWatch), and
## watches it into a ChallengeStats. When the fighter's bout_ended fires it
## writes ChallengeRecords, opens the ChallengeDebrief, and afterwards puts
## everything back (Tsumugi's own level, cap and spot: a board bout never
## touches her saved training, PartnerProgress; the wanderer walks off,
## Oboro is freed, the knowledge book is the shared one again).
##
## Modifiers:
## - knowledge: AS_KNOWN (your real record of them), UNKNOWN (a fresh book
##   for the bout: neither side knows the other) or KNOWN (a fresh book with
##   every part of their Hatsu known to you). A fresh book is never saved, so
##   the dossier you built stays as it was.
## - aura_halved: your reserve is held at half its size for the bout.
## "Two at once" is not offered: each bout owns its BoutHud and the bow-in
## holds the player, so two fighters on one player would overlap both.

signal finished(stats: ChallengeStats)

enum Knowledge { AS_KNOWN, UNKNOWN, KNOWN }
const KNOWLEDGE_NAMES := ["as you know them", "unknown to you", "known to you"]

## The marks, a few metres south-east of the board, on open ground clear of
## the dojo, the range lane and every WorldLayout footprint.
const PLAYER_MARK := Vector3(23.9, 0.02, 19.8)
const FIGHT_MARK := Vector3(27.5, 0.02, 19.8)
const FADE := 0.35

var active := false
var fighter: SparringPartner
var player: Node3D
var entry := {}
var level := 0
var knowledge := Knowledge.AS_KNOWN
var aura_halved := false
var stats: ChallengeStats
var records: ChallengeRecords
## Where a fighter made for the bout is added (the board's stage).
var stage: Node3D
var debrief: ChallengeDebrief

var _made := false
var _saved := {}
var _book: HatsuKnowledge.Book
var _fade_layer: CanvasLayer
var _fade: ColorRect
var _ko_open := false
var _ko_hit := false
var _guard_run := 0.0
var _ended := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if records == null:
		records = ChallengeRecords.shared()
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 70
	_fade_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.02, 0.03, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade)
	debrief = ChallengeDebrief.new()
	debrief.name = "Debrief"
	add_child(debrief)


static func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(d.x, d.z)


## Starts a bout against roster entry `entry_` at `level_`. False if it
## can't (a bout already on, no player, Tsumugi busy).
func begin(entry_: Dictionary, level_: int, knowledge_ := Knowledge.AS_KNOWN, halved := false) -> bool:
	if active or entry_.is_empty():
		return false
	player = get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return false
	entry = entry_
	level = clampi(level_, 0, OpponentTier.Level.MASTER)
	knowledge = knowledge_ as Knowledge
	aura_halved = halved
	fighter = _make_fighter()
	if fighter == null:
		return false
	stats = ChallengeStats.new()
	stats.opponent = String(entry.id)
	stats.opponent_name = String(entry.name)
	stats.level = level
	stats.knowledge = knowledge
	stats.aura_halved = aura_halved
	active = true
	_ended = false
	_run()
	return true


## The fighter for `entry` at `level`, placed on its mark.
func _make_fighter() -> SparringPartner:
	var yaw := yaw_to(FIGHT_MARK, PLAYER_MARK)
	match int(entry.kind):
		ChallengeRoster.Kind.TSUMUGI:
			var t := find_tsumugi(get_tree())
			if t == null or t.in_bout or t.drilling:
				return null
			_made = false
			_saved = {"level": t.level, "max_level": t.max_level, "home": t.home, "home_yaw": t.home_yaw}
			t.trains_up = false
			t.max_level = OpponentTier.Level.MASTER
			t.set_level(level)
			t.home = FIGHT_MARK
			t.home_yaw = yaw
			return t
		ChallengeRoster.Kind.WANDERER:
			var id := WandererIdentity.generate(int(entry.seed))
			var w := Wanderer.new()
			w.auto_life = false
			w.setup_identity(id, FIGHT_MARK, yaw)
			w.max_level = OpponentTier.Level.MASTER
			w.level = level as OpponentTier.Level
			w.greeted = true
			w.visible = false
			_stage().add_child(w)
			w.begin_life(Wanderer.Life.PAUSE, 1e9)
			_made = true
			return w
		ChallengeRoster.Kind.OBORO:
			var m := MentorFighter.new()
			m.name = "OboroRematch"
			m.free_rematch = true
			m.rematch_level = level as OpponentTier.Level
			m.max_level = OpponentTier.Level.MASTER
			m.level = level as OpponentTier.Level
			m.home = FIGHT_MARK
			m.home_yaw = yaw
			m.visible = false
			_stage().add_child(m)
			_made = true
			return m
	return null


func _stage() -> Node3D:
	if stage and is_instance_valid(stage):
		return stage
	return get_tree().current_scene as Node3D


## Tsumugi: the sparring partner that is neither a wanderer nor Oboro.
static func find_tsumugi(tree: SceneTree) -> SparringPartner:
	for node in tree.get_nodes_in_group(&"sparring_partner"):
		if node is SparringPartner and not (node is Wanderer) and not (node is MentorFighter):
			return node as SparringPartner
	return null


func _run() -> void:
	await _fade_to(1.0)
	if not active or not is_instance_valid(fighter):
		return
	var yaw := yaw_to(PLAYER_MARK, FIGHT_MARK)
	if player.has_method(&"teleport"):
		player.call(&"teleport", PLAYER_MARK, yaw)
	else:
		player.global_position = PLAYER_MARK
	var combat: Object = player.get(&"combat")
	if combat:
		combat.set(&"health", combat.get(&"max_health"))
	var nen: Object = player.get(&"nen")
	if nen:
		var aura: AuraState = nen.get(&"aura")
		aura.reserve = aura.stats.reserve_max * (0.5 if aura_halved else 1.0)
	if _made:
		fighter.place(FIGHT_MARK, yaw_to(FIGHT_MARK, PLAYER_MARK))
		fighter.visible = true
	else:
		fighter.reset_to(FIGHT_MARK, yaw_to(FIGHT_MARK, PLAYER_MARK))
	if knowledge != Knowledge.AS_KNOWN:
		_book = HatsuKnowledge.Book.new()
		_book.persist = false
		fighter.watch.bind(fighter, _book)
		var read := TargetRead.ensure(get_tree())
		if read:
			read.book = _book
	await get_tree().create_timer(0.25, false).timeout
	_connect(true)
	fighter.start_bout(player)
	if knowledge == Knowledge.KNOWN and fighter.watch.you and fighter.hatsu:
		seed_known(fighter.watch.you, fighter.hatsu.design)
	print("[challenge] %s at %s (Hatsu %s%s)" % [entry.name, OpponentTier.NAMES[level], KNOWLEDGE_NAMES[knowledge],
		", aura halved" if aura_halved else ""])
	_fade_to(0.0)


## Every part of every move of `design` known in `rec` (the KNOWN modifier).
static func seed_known(rec: HatsuKnowledge, design: HatsuDesign) -> void:
	if rec == null or design == null:
		return
	for move: Dictionary in design.moves:
		rec.gyo_read(move, 10.0 / maxf(rec.acuity, 0.1), 1.0, 1.0)
		rec.observe(move, HatsuKnowledge.Seen.HEARD)
		var facets: Array = rec.entry(move).facets
		for f in facets.size():
			facets[f] = HatsuKnowledge.KNOWN


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_fade, ^"color:a", alpha, FADE)
	await tween.finished


# --- Watching the bout ------------------------------------------------------------------

func _connect(on: bool) -> void:
	if not is_instance_valid(fighter) or not is_instance_valid(player):
		return
	var pairs: Array = [[fighter.bout_ended, _on_bout_ended], [fighter.hit_taken, _on_fighter_hit]]
	var combat: Object = player.get(&"combat")
	if combat:
		pairs.append([combat.hurt, _on_hurt])
		pairs.append([combat.guard_broken, _on_guard_broken])
		pairs.append([combat.strike_started, _on_player_strike])
	var nen: Object = player.get(&"nen")
	if nen and nen.has_signal(&"ren_flare"):
		pairs.append([nen.ren_flare, _on_flare])
	for pair: Array in pairs:
		var sig: Signal = pair[0]
		var call: Callable = pair[1]
		if on and not sig.is_connected(call):
			sig.connect(call)
		elif not on and sig.is_connected(call):
			sig.disconnect(call)


func _fighting() -> bool:
	return active and not _ended and is_instance_valid(fighter) and fighter.phase == SparringPartner.Phase.FIGHTING


func _on_fighter_hit(result: DamageModel.Result) -> void:
	if not _fighting() or result == null or result.outcome == GuardState.Outcome.PARRY:
		return
	if result.outcome == GuardState.Outcome.BREAK:
		stats.guard_breaks_them += 1
	if result.blocked:
		stats.they_blocked += 1
	elif result.damage > 0.0:
		stats.hits_landed += 1
		if _ko_open and not _ko_hit:
			_ko_hit = true
			stats.ko_landed += 1


func _on_hurt(result: DamageModel.Result) -> void:
	if not _fighting() or result == null or result.outcome == GuardState.Outcome.PARRY:
		return
	if result.blocked:
		stats.you_blocked += 1
		return
	if result.damage <= 0.0:
		return
	stats.hits_taken += 1
	var flow := _flow()
	if flow:
		if flow.ko_held or flow.ko_charge > 0.1:
			stats.hit_while_charging += 1
		if flow.bias > 0.3:
			stats.hit_leaning += 1


func _on_guard_broken() -> void:
	if _fighting():
		stats.guard_breaks_you += 1


func _on_player_strike(move: StrikeMove) -> void:
	if not _fighting():
		return
	var flow := _flow()
	var ko := (move and move.kind == StrikeMove.Kind.KO) or (flow and (flow.ko_held or flow.ko_charge > 0.1))
	if ko:
		stats.ko_attempts += 1
		_ko_open = true
		_ko_hit = false


func _on_flare(_strength: float, shoved: int) -> void:
	if _fighting() and shoved > 0:
		stats.flares_you += 1


func _flow() -> AuraFlow:
	var nen: Object = player.get(&"nen") if is_instance_valid(player) else null
	return nen.get(&"flow") as AuraFlow if nen else null


func _physics_process(delta: float) -> void:
	if not active or not is_instance_valid(player):
		return
	var nen: Object = player.get(&"nen")
	var combat: Object = player.get(&"combat")
	if aura_halved and nen and not _ended:
		var aura: AuraState = nen.get(&"aura")
		aura.reserve = minf(aura.reserve, aura.stats.reserve_max * 0.5)
	if not _fighting():
		return
	if nen:
		var aura: AuraState = nen.get(&"aura")
		var flow: AuraFlow = nen.get(&"flow")
		if aura.mode == AuraState.Mode.ZETSU or aura.is_exhausted:
			stats.bare_time += delta
		if flow.gyo_strength > 0.3:
			stats.gyo_time += delta
		if bool(nen.get(&"ken_active")):
			stats.ken_time += delta
		var pressing := fighter.act == SparringPartner.Act.TELL or fighter.act == SparringPartner.Act.STRIKE
		if pressing and flow.bias > 0.3:
			stats.offence_pressed += delta
	if combat:
		if bool(combat.get(&"guarding")):
			stats.guard_time += delta
			_guard_run += delta
			stats.longest_guard = maxf(stats.longest_guard, _guard_run)
		else:
			_guard_run = 0.0
		if _ko_open and not bool(combat.get(&"striking")):
			_ko_open = false


## The bout is over: the numbers from the opponent's notebook and the
## knowledge watch, the record, then the debrief once the bow is done.
func _on_bout_ended(outcome: String) -> void:
	if _ended:
		return
	_ended = true
	_connect(false)
	fill_from(stats, fighter, outcome)
	if fighter.hud:
		fighter.hud.hide_card()
	if outcome == "abandoned":
		_finish()
		return
	records.record(stats.opponent, level, stats.won, stats.seconds, stats.hits_taken)
	print("[challenge] %s %s: %s in %s, %d hits landed, %d taken" % [entry.name, OpponentTier.NAMES[level],
		"won" if stats.won else outcome, ChallengeRecords.clock(stats.seconds), stats.hits_landed, stats.hits_taken])
	await get_tree().create_timer(0.9, false).timeout
	if not is_inside_tree():
		return
	debrief.open(stats, records.entry(stats.opponent, level))
	await debrief.closed
	_finish()


## Fills the end-of-bout numbers of `s` from `f`'s notebook and watch.
static func fill_from(s: ChallengeStats, f: SparringPartner, outcome: String) -> void:
	s.outcome = outcome
	if f == null or not is_instance_valid(f):
		return
	var nb := f.notebook
	s.seconds = f.bout_time
	s.parries_you = nb.parried_her
	s.parries_them = nb.she_parried
	s.whiffs_you = nb.whiffs
	s.whiffs_punished = nb.punished
	s.punished_them = nb.punished_her
	s.thrown = nb.throws
	s.rhythm = nb.habit(&"rhythm")
	s.repeats = nb.habit(&"repeats")
	s.feints = nb.feints
	s.feints_bit = nb.bitten
	s.hidden_casts = nb.hidden_casts
	s.hidden_missed = nb.hidden_missed
	s.winded_them = nb.winded
	var casts := 0
	for reach: int in nb.hatsu_by_reach:
		casts += int(nb.hatsu_by_reach[reach])
	s.casts_you = casts
	s.casts_read = f.watch.answered + f.watch.braced


## Puts everything back the way the board found it.
func _finish() -> void:
	if is_instance_valid(fighter):
		fighter.watch.bind(fighter, null)
		if _made:
			var w := fighter as Wanderer
			if w:
				w.auto_life = true
				w.stay_left = 0.0
				if w.in_bout:
					w.reset_to(w.global_position, w.facing)
				w.depart()
			else:
				if fighter.in_bout:
					fighter.reset_to(fighter.global_position, fighter.facing)
				fighter.queue_free()
		else:
			fighter.trains_up = true
			# Her own cap back (Master only if she earned it, PartnerProgress).
			fighter.max_level = int(_saved.get("max_level", OpponentTier.Level.ADEPT)) as OpponentTier.Level
			fighter.set_level(int(_saved.get("level", fighter.level)))
			fighter.home = _saved.get("home", fighter.home)
			fighter.home_yaw = float(_saved.get("home_yaw", fighter.home_yaw))
			# Back to her own mat behind a short fade (the straight walk home
			# from here would cut through the dojo's posts).
			var t := fighter
			await _fade_to(1.0)
			if is_instance_valid(t):
				t.reset_to(t.home, t.home_yaw)
			_fade_to(0.0)
	var read := TargetRead.ensure(get_tree())
	if read and _book and read.book == _book:
		read.book = HatsuKnowledge.Book.shared()
	_book = null
	_ko_open = false
	_guard_run = 0.0
	active = false
	var done := stats
	fighter = null
	finished.emit(done)
