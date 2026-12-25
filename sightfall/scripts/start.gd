extends Control
## The first screen for one moment: on to the songs, or to the question who plays.


func _ready() -> void:
	App.open_screen.call_deferred("menu" if App.signed_in else "players")
