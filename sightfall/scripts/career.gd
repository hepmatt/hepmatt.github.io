class_name Career
## Where the player performs, how many come to listen, and what that pays. It
## starts in a bedroom with a webcam and ends in front of thousands under the
## open sky. Playing well brings more people the next time, and enough of them
## at once bring an offer from the next place. Kept in the same file as the
## scores: data gets {"career": {"at", "open", "fame", "best", "last"}}.

## pay: a poor and a great performance, in dollars. crowd: how many come at
## first, and how many when word has got around after "climb" great ones. goal:
## how many at once open the next place. set: seconds of music that make a full
## performance; brief: what the shortest piece still counts for. cheer: what is
## heard after a great performance besides applause. poor: what is heard after a
## poor one, see Crowd. fireworks: a great one ends with them.
const VENUES := [
	{"name": "Your bedroom", "where": "in the bedroom", "count": "Most viewers at once", "art": "bedroom", "what": "A webcam, bad lighting and three viewers. One of them is your mom.",
		"pay": [10, 100], "crowd": [24, 5000], "climb": 14.0, "goal": 1000, "word": "watching", "live": true, "set": 30.0, "brief": 0.6},
	{"name": "The Sticky Key", "where": "at The Sticky Key", "count": "Most listening at once", "art": "bar", "what": "A small bar. They talk, until somebody gives them a reason not to.",
		"pay": [50, 300], "crowd": [8, 48], "climb": 12.0, "goal": 40, "word": "listening", "set": 45.0, "brief": 0.5, "cheer": "few", "poor": "boo"},
	{"name": "The Low Ceiling", "where": "at The Low Ceiling", "count": "Tickets sold", "art": "club", "what": "A basement with two hundred tickets and one good spotlight.",
		"pay": [200, 1500], "crowd": [40, 200], "climb": 14.0, "goal": 200, "word": "in the room", "set": 60.0, "brief": 0.4, "seats": true, "cheer": "many", "poor": "boo"},
	{"name": "Marigold Hall", "where": "at Marigold Hall", "count": "Tickets sold", "art": "hall", "what": "A small concert hall with velvet, and people who read the program.",
		"pay": [1000, 8000], "crowd": [140, 650], "climb": 17.0, "goal": 650, "word": "in the seats", "set": 75.0, "brief": 0.3, "seats": true, "poor": "silence"},
	{"name": "The Halfmoon Bowl", "where": "at The Halfmoon Bowl", "count": "Tickets sold", "art": "bowl", "what": "Seventeen thousand people on a hillside, under the stars.",
		"pay": [8000, 60000], "crowd": [4000, 17500], "climb": 18.0, "goal": 17500, "word": "on the hillside", "set": 90.0, "brief": 0.25, "seats": true, "cheer": "far", "poor": "crickets", "fireworks": true},
]
## What the next place says when it calls.
const OFFERS := ["", "A bar saw your stream. The Sticky Key has a piano, a small stage and a free Friday.",
	"The whole bar went quiet, and people talk. The Low Ceiling would like to sell tickets.",
	"Sold out, and they want you upstairs. Marigold Hall has a proper curtain.",
	"Sold out again. The Halfmoon Bowl has 17,500 seats and an evening without rain."]
## A great performance is one that sounds right nearly all the time. Half of
## the notes is where sympathy ends.
const POOR := 0.5
const GREAT := 0.95
## Harder ways to play impress a little more.
const LEVEL := {"Arcade": {"Easy": 0.8, "Medium": 0.9, "Hard": 0.95, "Expert": 1.0}, "Virtuoso": {"Easy": 0.9, "Medium": 1.05, "Hard": 1.2}}
## What a piece still counts for when the same people heard it a moment ago.
const AGAIN := 0.5
const REMEMBER := 2  # performances
const WELL := 0.5  # a sold-out room only talks about a performance this good
## Nobody tips a stranger much. In the bedroom it takes some fame first.
const STRANGER := 0.28
const KNOWN := 0.18


static func open(data: Dictionary) -> void:
	if not data.get("career") is Dictionary:
		data["career"] = {}
	var c: Dictionary = data.career
	c.merge({"at": 0, "open": 0, "fame": [], "best": [], "last": []})
	for list in [c.fame, c.best]:
		while list.size() < VENUES.size():
			list.append(0.0)
	c.open = clampi(int(c.open), 0, VENUES.size() - 1)
	c.at = clampi(int(c.at), 0, c.open)


static func _of(data: Dictionary) -> Dictionary:
	if not data.has("career"):
		open(data)
	return data.career


## The number of the place the player performs in.
static func at(data: Dictionary) -> int:
	return int(_of(data).at)


static func venue(data: Dictionary) -> Dictionary:
	return VENUES[at(data)]


## Anywhere but at home a song is played live: at full speed, and nobody waits.
static func is_live(data: Dictionary) -> bool:
	return at(data) > 0


static func is_open(data: Dictionary, i: int) -> bool:
	return i <= int(_of(data).open)


static func choose(data: Dictionary, i: int) -> void:
	if is_open(data, i):
		_of(data).at = i


## The most people at once so far.
static func best(data: Dictionary, i: int) -> int:
	return int(_of(data).best[i])


## What it takes to get from this place to the next, or "" when the way is open.
static func goal(data: Dictionary, i: int) -> String:
	var v: Dictionary = VENUES[i]
	if i + 1 >= VENUES.size() or is_open(data, i + 1):
		return ""
	var next: String = VENUES[i + 1].name
	if v.has("seats"):
		return "Sell all %s tickets and play well, and %s will call. Best so far: %s." % [Scores.points(v.goal), next, Scores.points(best(data, i))]
	return "%s %s at once bring an offer from somewhere bigger. Most so far: %s." % [Scores.points(v.goal), "viewers" if v.has("live") else "listeners", Scores.points(best(data, i))]


## How many come today. A little more or less each time, so that it looks like
## people and not like a formula.
static func draw(data: Dictionary, i: int) -> int:
	var v: Dictionary = VENUES[i]
	var fame := float(_of(data).fame[i])
	var crowd: float = v.crowd[0] * pow(v.crowd[1] / float(v.crowd[0]), fame / v.climb)
	return roundi(minf(crowd * (1.0 + 0.06 * sin(fame * 7.0 + i)), v.crowd[1]))


## How well known the player has to be to fill this share of the place.
static func fame_for(i: int, share: float) -> float:
	var known := {"career": {"fame": VENUES.map(func(_v): return 0.0)}}
	while draw(known, i) < VENUES[i].crowd[1] * share:
		known.career.fame[i] += 0.1
	return known.career.fame[i]


## 0 for a poor performance, 1 for a great one.
static func quality(accuracy: float) -> float:
	return clampf(inverse_lerp(POOR, GREAT, accuracy), 0.0, 1.0)


## How much of a full performance a piece is. seconds is its length at full
## speed, speed is in percent.
static func size(i: int, seconds: float, speed: int) -> float:
	var v: Dictionary = VENUES[i]
	return clampf(seconds / v["set"], v.brief, 1.0) * minf(1.0, speed / 100.0)


## A finished performance. most is how many listened at once, full says that it
## was new or a new best. Returns {"venue", "pay", "crowd", "why": what made it
## smaller, "offer": the number of the place that opens, or -1}.
static func perform(data: Dictionary, song: String, level: float, speed: int, seconds: float, accuracy: float, most: int, full: bool) -> Dictionary:
	var c := _of(data)
	var i := at(data)
	var v: Dictionary = VENUES[i]
	var good := quality(accuracy)
	var part := size(i, seconds, speed)
	var why := []
	if seconds < v["set"] * 0.9:
		why.append("a short piece")
	if speed < 100:
		why.append("%d%% speed" % speed)
	if not full and song in c.last:
		part *= AGAIN
		why.append("a song they just heard")
	var reach := minf(1.0, STRANGER + KNOWN * float(c.fame[i])) if i == 0 else 0.35 + 0.65 * minf(1.0, draw(data, i) / float(v.crowd[1]))
	var pay := maxi(1, roundi((v.pay[0] + (v.pay[1] - v.pay[0]) * good * level * reach) * part))
	var out := {"venue": i, "pay": pay, "crowd": most, "why": why, "offer": -1}
	c.fame[i] = float(c.fame[i]) + good * level * part
	c.best[i] = maxi(int(c.best[i]), most)
	c.last.push_front(song)
	c.last.resize(mini(c.last.size(), REMEMBER))
	if most >= v.goal and i == int(c.open) and i + 1 < VENUES.size() and (good >= WELL or not v.has("seats")):
		c.open = i + 1
		out.offer = i + 1
	return out
