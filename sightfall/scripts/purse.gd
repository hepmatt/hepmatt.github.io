class_name Purse
## Performance money: what playing earns and the shop takes. It lies in the
## same file as the scores, see Scores, and has nothing to do with real money.
## data gets {"money", "owned": {name: true}}. Spending never touches the total
## that decides the rank.

const POINTS := 100  # that many points for a dollar


## Opens the purse of somebody who has none yet. Whoever played before there was
## a shop starts with what those points are worth.
static func open(data: Dictionary) -> void:
	if not (data.get("money") is float or data.get("money") is int):
		data["money"] = Scores.total(data) / POINTS
	if not data.get("owned") is Dictionary:
		data["owned"] = {}


static func money(data: Dictionary) -> int:
	return int(data.get("money", 0))


static func owned(data: Dictionary) -> Dictionary:
	return data.get("owned", {})


## Pays for a run that added so many points. Returns the dollars.
static func pay(data: Dictionary, points: int) -> int:
	var dollars := ceili(points / float(POINTS))
	data["money"] = money(data) + dollars
	return dollars


## What stands between the player and a thing, or "" when it can be bought.
static func hurdle(data: Dictionary, name_: String) -> String:
	var it := Goods.find(name_)
	if it.is_empty():
		return "Not for sale"
	var step: int = it.get("step", 0)
	if Scores.step(Scores.total(data)) < step:
		return "For the rank of %s and up" % Scores.rank(step)
	if money(data) < it.price:
		return "%s more to go" % dollars(it.price - money(data))
	return ""


static func buy(data: Dictionary, name_: String) -> bool:
	if Goods.owns(owned(data), name_) or hurdle(data, name_):
		return false
	data["money"] = money(data) - int(Goods.find(name_).price)
	data.get_or_add("owned", {})[name_] = true
	return true


## 1240 as $1,240.
static func dollars(n: int) -> String:
	return "$" + Scores.points(n)
