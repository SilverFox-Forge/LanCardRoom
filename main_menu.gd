extends CenterContainer


func _ready() -> void:
	var root := get_tree().root
	if not root.has_meta("lan_room_notice"):
		return
	var notice: String = root.get_meta("lan_room_notice")
	root.remove_meta("lan_room_notice")
	var status: Label = $Panel/Menu/Status
	status.text = notice
	status.visible = not notice.is_empty()


func _open_solo_table() -> void:
	get_tree().change_scene_to_file("res://games/old_maid/solo_screen.tscn")

func _open_lan(joining: bool) -> void:
	var screen = preload("res://network/lan_screen.gd")
	screen.open_for_join = joining
	get_tree().change_scene_to_file("res://network/lan_screen.tscn")
