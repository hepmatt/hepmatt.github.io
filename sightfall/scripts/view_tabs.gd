class_name ViewTabs
extends HBoxContainer
## Two buttons to choose between the whole hall and the plain practice view.
## They also follow the V key, which switches at any time.

var _tabs := {}


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	for v in App.VIEWS:
		var b := App.button(v + " view", App.set_view.bind(v))
		b.toggle_mode = true
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 130
		add_child(b)
		_tabs[v] = b
	App.view_changed.connect(_mark)
	_mark()


func _mark() -> void:
	for v in _tabs:
		_tabs[v].set_pressed_no_signal(v == App.settings.view)
