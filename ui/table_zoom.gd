extends RefCounted
## Game screens draw a little smaller than menus, so tables with many players,
## name labels and speech bubbles have room. The whole window is zoomed out while
## a game screen is open and restored when it closes.

const TABLE := 0.85


static func apply(screen: Control) -> void:
	screen.get_window().content_scale_factor = TABLE
	screen.tree_exiting.connect(func() -> void:
		var window := screen.get_window()
		if window != null:
			window.content_scale_factor = 1.0)
