class_name VenueBar
extends VBoxContainer
## What a performance paid, how many listened, and how far it is to the next
## place. night is what Career.perform returned.


func _init(night: Dictionary) -> void:
	var v: Dictionary = Career.VENUES[night.venue]
	add_theme_constant_override("separation", 3)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(App.label("+%s" % Purse.dollars(night.pay), 21, App.GOLD, App.body_bold))
	var why := " and ".join(night.why.slice(-2))
	if night.why.size() > 2:
		why = night.why[0] + ", " + why
	var where := App.label(v.where + (", less for " + why if why else ""), 17, App.IVORY)
	where.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(where)
	row.add_child(App.label("%s: %s of %s" % [v.count, Scores.points(night.crowd), Scores.points(v.goal)], 17, App.IVORY if night.crowd < v.goal else App.GOLD))
	add_child(row)
	if night.offer >= 0:
		var news := App.label(Career.OFFERS[night.offer], 19, App.GOLD, App.body_bold)
		news.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(news)
