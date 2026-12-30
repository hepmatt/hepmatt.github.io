class_name Mood
extends RefCounted
## Turns how the playing goes into two numbers for the background: heat, which
## good playing builds up, and strain, which a rough patch brings on.
## Both follow the last several notes, so a single slip never takes over.

const BUILD := 1.0 / 28.0  # clean chords or notes from cold to a full fire: 28
const COOL := 0.1
const MEMORY := 0.14  # how much one note moves the recent form
const START := 0.75

var heat := 0.0
var strain := 0.0
var form: float:
	get: return _form

var _heat := 0.0
var _form := START
var _together := {}
var _judged := 0.0


## A chord counts once, however many keys it has.
func _init(notes: Array) -> void:
	for n in notes:
		_together[_moment(n.t)] = _together.get(_moment(n.t), 0) + 1


func hit(note: Dictionary, credit: float) -> void:
	_judged += _share(note)
	_heat = minf(1.0, _heat + BUILD * credit * _share(note))
	_form = lerpf(_form, credit, MEMORY * _share(note))


func miss(note: Dictionary) -> void:
	_slip(_share(note))


func wrong_key() -> void:
	_slip(0.7)


## A full fire, for a new best.
func celebrate() -> void:
	_heat = 1.0
	_form = 1.0


## Eases what is shown towards what was played, so nothing jumps.
func update(delta: float) -> void:
	var rough := smoothstep(0.55, 0.25, _form)
	strain = lerpf(strain, rough, 1.0 - exp(-delta * 1.6))
	heat = lerpf(heat, _heat * (1.0 - 0.6 * rough), 1.0 - exp(-delta * 1.8))


## How many notes were hit or missed since this was last asked.
func judged() -> float:
	var out := _judged
	_judged = 0.0
	return out


func _slip(share: float) -> void:
	_judged += share
	_heat *= 1.0 - COOL * share
	_form = lerpf(_form, 0.0, MEMORY * share)


func _share(note: Dictionary) -> float:
	return 1.0 / _together.get(_moment(note.t), 1)


func _moment(t: float) -> int:
	return roundi(t * 50)
