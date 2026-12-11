extends RefCounted
## The portable release runs a temporary copy of itself to replace the closed game.

const MODE := "--apply-game-update"
const FOLDER := "user://updates"
const LIMIT := 256 * 1024 * 1024
const ERROR_FILE := FOLDER + "/install-error.txt"


static func start(archive: String, sha256: String) -> bool:
	var executable := OS.get_executable_path()
	var helper := FOLDER.path_join("LanCardRoom-update-helper.exe")
	if DirAccess.copy_absolute(executable, helper) != OK:
		return false
	var args := PackedStringArray(["--headless", "--", MODE, executable, archive, sha256, str(OS.get_process_id())])
	return OS.create_process(ProjectSettings.globalize_path(helper), args, false) > 0


static func run_if_requested(tree: SceneTree) -> bool:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0] != MODE or OS.get_name() != "Windows" or OS.has_feature("editor"):
		return false
	_apply.call_deferred(tree, args)
	return true


static func _apply(tree: SceneTree, args: PackedStringArray) -> void:
	if args.size() != 5 or not args[4].is_valid_int():
		tree.quit(1)
		return
	var executable := args[1]
	var archive := args[2]
	var digest := args[3]
	var original_pid := int(args[4])
	var helper := OS.get_executable_path()
	if not executable.is_absolute_path() or executable == helper or executable.get_extension().to_lower() != "exe" or original_pid <= 0:
		tree.quit(1)
		return
	if FileAccess.get_sha256(executable) != FileAccess.get_sha256(helper):
		tree.quit(1)
		return
	for attempt in range(100):
		if not OS.is_process_running(original_pid):
			break
		await tree.create_timer(0.2).timeout
	if OS.is_process_running(original_pid):
		_fail(tree, executable, "The old game didn’t close in time.", false)
		return
	if not archive.begins_with(FOLDER + "/LanCardRoom-") or archive.get_file() != archive.trim_prefix(FOLDER + "/") or not archive.ends_with("-Windows-x64.zip") or FileAccess.get_sha256(archive) != digest:
		_fail(tree, executable, "The downloaded update failed verification.")
		return
	var zip := ZIPReader.new()
	if zip.open(archive) != OK or not zip.file_exists("LanCardRoom.exe"):
		_fail(tree, executable, "The update archive couldn’t be opened.")
		return
	var bytes := zip.read_file("LanCardRoom.exe")
	zip.close()
	if bytes.size() < 1024 or bytes.size() > LIMIT or bytes[0] != 0x4d or bytes[1] != 0x5a:
		_fail(tree, executable, "The update did not contain the expected Windows game.")
		return
	var staged := executable + ".update-" + str(OS.get_process_id())
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		_fail(tree, executable, "The game folder isn’t writable.")
		return
	var written := file.store_buffer(bytes)
	file.close()
	if not written:
		DirAccess.remove_absolute(staged)
		_fail(tree, executable, "Could not write the update.")
		return
	var backup := executable + ".previous"
	if DirAccess.rename_absolute(executable, backup) != OK:
		DirAccess.remove_absolute(staged)
		_fail(tree, executable, "Windows couldn’t move the old game.")
		return
	if DirAccess.rename_absolute(staged, executable) != OK:
		DirAccess.rename_absolute(backup, executable)
		DirAccess.remove_absolute(staged)
		_fail(tree, executable, "Windows couldn’t replace the old game.")
		return
	if OS.create_process(executable, [], false) <= 0:
		DirAccess.rename_absolute(backup, executable)
		_fail(tree, executable, "The updated game couldn’t launch.")
		return
	tree.quit()


static func _fail(tree: SceneTree, executable: String, message: String, restart := true) -> void:
	var file := FileAccess.open(ERROR_FILE, FileAccess.WRITE)
	if file != null:
		file.store_string(message)
		file.close()
	if restart and FileAccess.file_exists(executable):
		OS.create_process(executable, [], false)
	tree.quit(1)
