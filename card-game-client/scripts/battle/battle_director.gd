extends RefCounted

signal started(event: Dictionary)
signal applied(effect: Dictionary, instant: bool)
signal ended()
signal finished()

var units: Dictionary[int, Dictionary] = {}
var events: Array[Dictionary] = []
var rounds: Array[int] = []
var result: Dictionary
var speed: float = 1.0
var index: int = -1
var current_round: int = 0
var duration: float = 0.0
var elapsed: float = 0.0
var impacted: bool = false
var done: bool = true

static func key(ref: Dictionary) -> int:
	return ref.pos if ref.attacker else -ref.pos

func prepare(report: Dictionary, rewards: Array = []) -> void:
	units.clear()
	events.clear()
	rounds.clear()
	index = -1
	impacted = false
	done = false
	current_round = 0
	speed = 1.0
	for side: String in ["attacker", "defender"]:
		for snap: Dictionary in report[side].units:
			var id: int = snap.pos if side == "attacker" else -snap.pos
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
	current_round = rounds[index]
	var event: Dictionary = events[index]
	match event.kind:
		"ULTIMATE": duration = 1.85
		"NORMAL": duration = 1.12
		"BUFF_REMOVE": duration = 0.06
		"POISON": duration = 0.34
		_: duration = 0.65
	elapsed = 0.0
	impacted = false
	started.emit(event)

func _impact(instant: bool) -> void:
	impacted = true
	for effect: Dictionary in events[index].effects:
		var unit: Dictionary = units[key(effect.target)]
		unit.hp = effect.hp_after
		unit.rage = effect.rage_after
		match effect.kind:
			"BUFF_APPLY": unit.buffs[effect.buff] = effect.duration
			"BUFF_REMOVE": unit.buffs.erase(effect.buff)
			"DEATH": unit.dead = true
		applied.emit(effect, instant)

# The same scaled clock drives movement, the impact frame and recovery.
func advance(delta: float) -> void:
	if done:
		return
	if index < 0:
		_next()
	var left: float = delta * speed
	while left > 0.0 and not done:
		var step: float = minf(duration - elapsed, left)
		elapsed += step
		left -= step
		if not impacted and elapsed >= duration * 0.5:
			_impact(false)
		if elapsed >= duration:
			ended.emit()
			_next()

func skip() -> void:
	if done:
		return
	if index < 0:
		index = 0
	while index < events.size():
		current_round = rounds[index]
		if not impacted:
			_impact(true)
		index += 1
		impacted = false
	done = true
	finished.emit()
