extends CenterContainer

const Updater = preload("res://updates/release_updater.gd")


func _ready() -> void:
	if Updater.WindowsUpdate.run_if_requested(get_tree()):
		return
	if OS.get_name() in ["Windows", "Android"]:
		var updater := Updater.new()
		var update_button: Button = $Panel/Menu/Updates
		update_button.show()
		update_button.pressed.connect(updater.press)
		updater.changed.connect(func(text: String, enabled: bool) -> void:
			update_button.text = text
			update_button.disabled = not enabled
		)
		add_child(updater)
	var root := get_tree().root
	if FileAccess.file_exists(Updater.WindowsUpdate.ERROR_FILE):
		var update_status: Label = $Panel/Menu/Status
		update_status.text = FileAccess.get_file_as_string(Updater.WindowsUpdate.ERROR_FILE)
		update_status.visible = true
		DirAccess.remove_absolute(Updater.WindowsUpdate.ERROR_FILE)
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
