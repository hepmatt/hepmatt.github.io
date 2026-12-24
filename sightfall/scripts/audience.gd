class_name Audience
extends RefCounted
## The people listening to one performance, counted while it goes on. A webcam
## starts with three viewers. In a bar everybody is there from the start, but
## not everybody listens. Where tickets are sold, the seats are taken either
## way, and how well it goes only shows in how still they are.

const FEW := 3
const NOTED := 0.6  # the share of the piece after which everyone has noticed

var venue := {}
var draw := 0  # how many could be listening
var most := 0
var hush := 0.0  # 0 everybody talks, 1 nobody breathes
var claps := 0.0  # 1 while they applaud a great performance

var _here := 0.0


func _init(place: Dictionary, come: int) -> void:
	venue = place
	draw = come
	_here = draw if venue.has("seats") else minf(FEW, draw)
	most = here()


func here() -> int:
	return roundi(_here)


## form is how the last several notes went, see Mood. done is the share of the
## piece that is over.
func update(form: float, heat: float, done: float, delta: float) -> void:
	hush = lerpf(hush, smoothstep(0.35, 0.85, form) * lerpf(0.45, 1.0, smoothstep(0.1, 0.7, heat)), 1.0 - exp(-delta * 0.9))
	if not venue.has("seats"):
		var few := minf(FEW, draw)
		var goal := few + (draw - few) * smoothstep(-0.12, NOTED, done) * smoothstep(0.3, 0.9, form)
		_here = lerpf(_here, goal, 1.0 - exp(-delta * 0.9))
	most = maxi(most, here())
