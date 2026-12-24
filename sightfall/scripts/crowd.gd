class_name Crowd
extends Node3D
## The people in the place, seen and heard. They go quiet when the playing is
## good and start to talk when it isn't.

var audience: Audience  # the performance they listen to, or nobody plays


func fill(_art: String) -> void:
	pass


func listen(to: Audience) -> void:
	audience = to


func applaud(amount: float) -> void:
	if audience:
		audience.claps = maxf(0.05, amount)


func live(_heat: float, _delta: float) -> void:
	pass
