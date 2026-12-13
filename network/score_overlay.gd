extends ColorRect
## The Scores popup both tables share: a dimmed layer with the scoreboard in the middle.

const Scoreboard = preload("res://network/scoreboard.gd")
const Style = preload("res://ui/style.gd")

## Gets focus back when the popup closes.
var return_focus: Control

var _scores := Scoreboard.new()


func _ready() -> void:
	color = Style.SHADE
	hide()
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scores.closable = true
	center.add_child(_scores)
	_scores.close_requested.connect(close)


func open(session: Node, view: Dictionary) -> void:
	refresh(session, view)
	show()
	_scores.focus_close()


func refresh(session: Node, view: Dictionary) -> void:
	_scores.faces = view.get("seat_faces", [])
	_scores.show_players(session.players(), session.local_player_id(), -1, view.get("seat_names", []))


func close() -> void:
	hide()
	if return_focus != null and is_instance_valid(return_focus) and return_focus.is_visible_in_tree():
		return_focus.grab_focus()


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
