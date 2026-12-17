extends RefCounted

const CONFIG = preload("res://assets/configs/skill_vfx.json")
const INTRO: float = 0.85
const DASH: float = 0.40
signal stepped(dt: float)
signal speed_changed(value: float)
signal started(event: Dictionary)
signal applied(effect: Dictionary, instant: bool)
signal ended()
signal finished()

var acted: Dictionary = {}
var expiry: Dictionary = {}
var damage: Dictionary[int,int] = {}
var units: Dictionary[int, Dictionary] = {}
var events: Array[Dictionary] = []
var rounds: Array[int] = []
var result: Dictionary
var speed: float = 1.0:
	set(value):
		speed = value
		speed_changed.emit(value)
var intro: float
var dash: float
var strike: float
var impact: float
var recovery: float
var skipped: bool
var index: int = -1
var current_round: int = 0
var duration: float = 0.0
var elapsed: float = 0.0
var impacted: bool = false
var done: bool = true

static func key(ref: Dictionary) -> int:
	return ref.pos if ref.attacker else -ref.pos

func prepare(report: Dictionary, rewards: Array = []) -> void:
	acted.clear()
	expiry.clear()
	damage.clear()
	units.clear()
	events.clear()
	rounds.clear()
	index = -1
	impacted = false
	done = false
	skipped = false
	current_round = 0
	speed = 1.0
	for side: String in ["attacker", "defender"]:
		for snap: Dictionary in report[side].units:
			var id: int = snap.pos if side == "attacker" else -snap.pos
			if id>0:
				damage[id] = 0
			units[id] = {"hero": snap.hero_id, "max_hp": snap.attr.hp, "hp": snap.attr.hp,
				"rage": snap.rage, "buffs": {}, "dead": false}
	for log: Dictionary in report.rounds:
		for event: Dictionary in log.events:
			rounds.append(log.round)
			events.append(event)
	result = {"won": report.attacker_won, "timeout": report.timeout,
		"damage": report.total_damage, "rewards": rewards}

func _next() -> void:
	index += 1
	if index >= events.size():
		done = true
		finished.emit()
		return
	_round()
	var event: Dictionary = events[index]
	var ultimate: bool = event.kind=="ULTIMATE"
	intro = INTRO if ultimate else 0
	dash = 0
	match event.kind:
		"ULTIMATE","NORMAL":
			var cfg: Dictionary = CONFIG.data.get(str(event.skill_id),{})
			if cfg.get("anim_type","")=="melee_dash":
				dash = DASH
			# HeroRig2D skill and attack run for 36 and 26 frames at 24 fps.
			duration = intro+dash*2+(36.0 if ultimate else 26.0)/24.0
		"BUFF_REMOVE": duration = 0.06
		"POISON": duration = 0.34
		_: duration = 0.65
	strike = intro+dash
	recovery = duration-dash
	impact = strike+(recovery-strike)*(0.60 if ultimate else 0.5)
	elapsed = 0.0
	impacted = false
	started.emit(event)

func _round() -> void:
	if current_round!=rounds[index]:
		acted.clear()
		current_round = rounds[index]
		for slot: int in expiry:
			for buff: String in units[slot].buffs:
				units[slot].buffs[buff] = maxi(1,expiry[slot][buff]-current_round)

func _impact(instant: bool) -> void:
	impacted = true
	var source: int = key(events[index].actor)
	for effect: Dictionary in events[index].effects:
		var target: int = key(effect.target)
		if source>0 and target<0 and effect.kind=="DAMAGE":
			damage[source] += effect.amount
		var unit: Dictionary = units[target]
		unit.hp = effect.hp_after
		unit.rage = effect.rage_after
		match effect.kind:
			"BUFF_APPLY":
				unit.buffs[effect.buff] = effect.duration
				if not expiry.has(target):
					expiry[target] = {}
				var deferred: bool = effect.buff=="POISON" or (effect.buff=="STUN" and acted.has(target))
				expiry[target][effect.buff] = current_round+effect.duration+int(deferred)
			"BUFF_REMOVE": unit.buffs.erase(effect.buff)
			"DEATH": unit.dead = true
		applied.emit(effect, instant)
	if events[index].kind in ["NORMAL","ULTIMATE","SKIP_STUNNED"]:
		acted[source] = true

# The same scaled clock drives movement, the impact frame and recovery.
func advance(delta: float) -> void:
	if done:
		return
	if index < 0:
		_next()
	var left: float = delta * speed
	while left > 0.0 and not done:
		# Split slow frames at phase changes before delivering the next report effect.
		var boundary: float = duration
		for at: float in [intro,strike,impact,recovery]:
			if at>elapsed:
				boundary = at
				break
		var next: float = minf(boundary,elapsed+left)
		var step: float = next-elapsed
		elapsed = next
		left = 0 if next<boundary else left-step
		stepped.emit(step)
		if not impacted and elapsed >= impact:
			_impact(false)
		if elapsed >= duration:
			ended.emit()
			_next()

func skip() -> void:
	if done:
		return
	skipped = true
	if index < 0:
		index = 0
	while index < events.size():
		_round()
		if not impacted:
			_impact(true)
		index += 1
		impacted = false
	done = true
	finished.emit()
