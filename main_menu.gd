extends Control

const Updater = preload("res://updates/release_updater.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const SaveData = preload("res://ui/save_data.gd")


func _ready() -> void:
	if Updater.WindowsUpdate.run_if_requested(get_tree()):
		return
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	%Version.text = "v" + version
	%Version.visible = not version.is_empty()
	var stars := SaveData.total_stars()
	var level := SaveData.next_level(Levels.count())
	%Progress.text = "Garden Journey · Level %d · ★ %d" % [level, stars] if stars > 0 else "%d levels to explore" % Levels.count()
	resized.connect(_layout_menu)
	_layout_menu()

	if OS.get_name() in ["Windows", "Android"]:
		var updater := Updater.new()
		var update_button: Button = %Updates
		update_button.show()
		update_button.pressed.connect(updater.press)
		updater.changed.connect(func(text: String, enabled: bool) -> void:
			update_button.text = text
			update_button.tooltip_text = text
			update_button.disabled = not enabled
		)
		add_child(updater)
	var root := get_tree().root
	if FileAccess.file_exists(Updater.WindowsUpdate.ERROR_FILE):
		var update_status: Label = %Status
		update_status.text = FileAccess.get_file_as_string(Updater.WindowsUpdate.ERROR_FILE)
		update_status.visible = true
		DirAccess.remove_absolute(Updater.WindowsUpdate.ERROR_FILE)
	if not root.has_meta("lan_room_notice"):
		return
	var notice: String = root.get_meta("lan_room_notice")
	root.remove_meta("lan_room_notice")
	var status: Label = %Status
	status.text = notice
	status.visible = not notice.is_empty()


func _layout_menu() -> void:
	var stacked := size.x < 680 or size.y > size.x
	var layout: BoxContainer = %Layout
	var icon: TextureRect = %Icon
	layout.vertical = stacked
	icon.custom_minimum_size = Vector2(92, 92) if stacked else Vector2(126, 126)


func _open_solo_table() -> void:
	get_tree().change_scene_to_file("res://games/old_maid/solo_screen.tscn")


func _open_lan(joining: bool) -> void:
	var screen = preload("res://network/lan_screen.gd")
	screen.open_for_join = joining
	get_tree().change_scene_to_file("res://network/lan_screen.tscn")
