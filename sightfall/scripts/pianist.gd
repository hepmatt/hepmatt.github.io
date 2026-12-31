class_name Pianist
extends Node3D
## The player at the instrument. The hands go where the song is and the
## fingers press what is sounding, all worked out here from the notes, with no
## recorded animation. Sizes are metres, with the keyboard's front at z = 0.

const KEY_TOP := 0.742
const TOUCH := -0.055  # how far in the fingertips land
const WHITE := 1.225 / 52
const AHEAD := 0.45  # seconds the hands look ahead

var body: Skeleton3D
var keys := Vector2i(21, 108)  # the lowest and the highest of the instrument

var _bones := {}
var _hands: Array = []  # left, then right
var _notes: Array = []  # {t, d, x, h}, in order
var _at := 0
var _last := 0.0
var _clock := 0.0
var _lean := 0.0


## Puts another player on the bench. Every body brings its own skeleton, with
## the same names, so the reach is measured again.
func seat(skeleton: Skeleton3D) -> void:
	if body:
		body.queue_free()
	body = skeleton
	add_child(body)
	_bones.clear()
	for i in body.get_bone_count():
		_bones[body.get_bone_name(i)] = i
	_hands = ["_L", "_R"].map(_measure)
	move(_last, 0.0, 0.0)


func _spot(bone: String) -> Vector3:
	return body.get_bone_global_rest(_bones[bone]).origin


## What the hand looks like at rest, so that it can be turned to the keys.
func _measure(s: String) -> Dictionary:
	var wrist := _spot("wrist" + s)
	var front := (_spot("finger3-1" + s) - wrist).normalized()
	var across := _spot("finger5-1" + s) - _spot("finger2-1" + s)
	if s == "_L":
		across = -across
	var up := (-front).cross(across).normalized()
	across = up.cross(-front).normalized()
	var own := Basis(across, up, -front)
	var tip := _spot("finger3-3" + s) + (_spot("finger3-3" + s) - _spot("finger3-2" + s)) * 0.9 - wrist
	return {"s": s, "side": -1.0 if s == "_L" else 1.0, "own": own.inverse(), "reach": tip.dot(front), "drop": -tip.dot(up), "curl": own * Vector3.LEFT,
		"upper": _spot("lowerarm01" + s) - _spot("upperarm01" + s), "lower": wrist - _spot("lowerarm01" + s),
		"x": -0.18 if s == "_L" else 0.18, "x_speed": 0.0, "lift": 0.0, "lift_speed": 0.0, "press": [0.0, 0.0, 0.0, 0.0, 0.0], "until": [-9.0, -9.0, -9.0, -9.0, -9.0]}


static func key_x(midi: int) -> float:
	var whites := 0
	for m in range(21, midi):
		whites += 0 if Theory.is_black(m) else 1
	return -0.6125 + (whites + (0.0 if Theory.is_black(midi) else 0.5)) * WHITE


## A short keyboard has no key for some notes. They are played in the nearest
## octave that it has.
func _on_keys(midi: int) -> int:
	while midi < keys.x:
		midi += 12
	while midi > keys.y:
		midi -= 12
	return midi


## The notes to play along with: everything in the song, as written.
func follow(notes: Array) -> void:
	var spots := {}
	_notes = notes.map(func(n):
		var m: int = n.get("o", n.m)
		if not spots.has(m):
			spots[m] = key_x(_on_keys(m))
		return {"t": n.t, "d": n.d, "x": spots[m], "h": 1 - int(n.get("side", n.h))})
	_notes.sort_custom(func(a, b): return a.t < b.t)
	_at = 0
	_last = -99.0


func move(now: float, heat: float, delta: float) -> void:
	if _hands.is_empty():
		return
	_clock += delta
	if now < _last - 0.5:
		_at = 0
	_last = now
	while _at < _notes.size() and _notes[_at].t < now - 0.02:
		_strike(_notes[_at], now)
		_at += 1
	_aim(now, delta)
	_sway(now, heat, delta)
	for hand in _hands:
		_place(hand, now, delta)


## Gives a note to the finger that lies nearest to it.
func _strike(n: Dictionary, now: float) -> void:
	if now - n.t > 0.3:
		return
	var hand: Dictionary = _hands[n.h]
	var finger := clampi(roundi((n.x - hand.x) / WHITE * hand.side) + 2, 0, 4)
	hand.until[finger] = now + clampf(n.d * 0.9, 0.08, 1.2)
	hand.lift = minf(hand.lift, 0.004)
	hand.lift_speed = 0.0


## Moves each hand towards the middle of what it plays next.
func _aim(now: float, delta: float) -> void:
	var sum := [0.0, 0.0]
	var weight := [0.0, 0.0]
	var next := [9.0, 9.0]
	for i in range(_at, _notes.size()):
		var n: Dictionary = _notes[i]
		if n.t > now + AHEAD:
			break
		var w: float = 1.0 / (0.05 + n.t - now + 0.02)
		sum[n.h] += n.x * w
		weight[n.h] += w
		next[n.h] = minf(next[n.h], n.t - now)
	for h in 2:
		var hand: Dictionary = _hands[h]
		var goal: float = sum[h] / weight[h] if weight[h] > 0.0 else hand.x
		# The arms do not cross, and they do not reach past the last key.
		var low := key_x(keys.x) + 0.01
		var high := key_x(keys.y) - 0.01
		goal = clampf(goal, low, 0.30) if h == 0 else clampf(goal, -0.22, high)
		if h == 1:
			goal = maxf(goal, _hands[0].x + 0.13)
		_glide(hand, "x", goal, 0.085, delta)
		var up := 0.022 if next[h] < 0.16 and next[h] > 0.03 else 0.006
		_glide(hand, "lift", up, 0.045, delta)

## Towards a goal like something with weight: it speeds up and slows down, and
## never starts or stops at once. takes: about how many seconds.
func _glide(hand: Dictionary, what: String, goal: float, takes: float, delta: float) -> void:
	if delta <= 0.0:
		return
	var pull := 2.0 / takes
	var fade := exp(-pull * delta)
	var away: float = hand[what] - goal
	var rush: float = (hand[what + "_speed"] + pull * away) * delta
	hand[what + "_speed"] = (hand[what + "_speed"] - pull * rush) * fade
	hand[what] = goal + (away + rush) * fade


func _turn(bone: String, angles: Vector3) -> void:
	body.set_bone_pose_rotation(_bones[bone], Quaternion.from_euler(angles))


## Breathing, leaning into the music, and eyes that go with the hands.
func _sway(now: float, heat: float, delta: float) -> void:
	var middle: float = (_hands[0].x + _hands[1].x) / 2
	_lean = lerpf(_lean, middle, 1.0 - exp(-delta * 1.5))
	var wave := sin(now * 1.15) * (0.012 + 0.035 * heat)
	_turn("spine05", Vector3(-0.02 - 0.05 * heat + 0.008 * sin(_clock * 1.4) + wave, 0.0, -_lean * 0.12))
	_turn("spine03", Vector3(wave * 0.8, -_lean * 0.15, -_lean * 0.08))
	_turn("spine01", Vector3(0.006 * sin(_clock * 1.4), 0.0, 0.0))
	_turn("neck02", Vector3(wave, -_lean * 0.5, 0.0))
	_turn("head", Vector3(-0.05 + 0.05 * sin(now * 1.15 + 0.7) * (0.4 + heat), -_lean * 0.8, 0.03 * sin(now * 0.57)))


## Two-bone reach from the shoulder to where the wrist has to be.
func _place(hand: Dictionary, now: float, delta: float) -> void:
	var s: String = hand.s
	var toe: float = -hand.side * 0.10 + hand.x * 0.35
	var front := Vector3(toe, -0.12, -1.0).normalized()
	var across := front.cross(Vector3.UP).normalized()
	var up := across.cross(front)
	var grip: Basis = Basis(across, up, -front) * hand.own
	var wrist: Vector3 = Vector3(hand.x, KEY_TOP + hand.lift, TOUCH) - front * hand.reach + up * hand.drop
	var start := body.get_bone_global_pose(_bones["shoulder01" + s])
	var shoulder: Vector3 = start * body.get_bone_rest(_bones["upperarm01" + s]).origin
	var a: float = hand.upper.length()
	var b: float = hand.lower.length()
	var way: Vector3 = wrist - shoulder
	var far := clampf(way.length(), 0.05, (a + b) * 0.998)
	way = way.normalized()
	var along := (a * a - b * b + far * far) / (2.0 * far)
	var out := sqrt(maxf(0.0, a * a - along * along))
	var bend := Vector3(hand.side * 0.55, -1.0, 0.35)
	bend = (bend - way * bend.dot(way)).normalized()
	var elbow: Vector3 = shoulder + way * along + bend * out
	var upper := Quaternion(hand.upper.normalized(), (elbow - shoulder).normalized())
	var lower := Quaternion(hand.lower.normalized(), (wrist - elbow).normalized())
	var palm := grip.get_rotation_quaternion()
	var twist := lower.slerp(palm, 0.45)
	var above := start.basis.get_rotation_quaternion()
	body.set_bone_pose_rotation(_bones["upperarm01" + s], above.inverse() * upper)
	body.set_bone_pose_rotation(_bones["lowerarm01" + s], upper.inverse() * lower)
	body.set_bone_pose_rotation(_bones["lowerarm02" + s], lower.inverse() * twist)
	body.set_bone_pose_rotation(_bones["wrist" + s], twist.inverse() * palm)
	for i in 5:
		var down: bool = hand.until[i] > now
		hand.press[i] = lerpf(hand.press[i], 1.0 if down else 0.0, 1.0 - exp(-delta * (40.0 if down else 14.0)))
		var angle: float = (-0.10 if i else -0.03) + hand.press[i] * (0.24 if i else 0.10)
		body.set_bone_pose_rotation(_bones["finger%d-1%s" % [i + 1, s]], Quaternion(hand.curl, angle))
		if i:  # the next joint gives in a little, as it does under weight
			body.set_bone_pose_rotation(_bones["finger%d-2%s" % [i + 1, s]], Quaternion(hand.curl, -0.10 * hand.press[i]))
