extends RefCounted
## Avatar frames: shop-only decorations drawn around a round portrait.
## Owned frames are saved as shop/frame_N; the one in use is prefs/frame (-1 = none).
## Use Frames.my_portrait(d) for your own portrait outside the tables, or
## Frames.decorate(portrait, d) on any portrait made by Scoreboard.round_portrait(face, d).

const SaveData = preload("res://ui/save_data.gd")
const Profile = preload("res://ui/profile.gd")
## [name, texture, price]. The ring art is 512 px with a hole of about 360 px.
const LIST := [
	["Gold", "res://assets/shop/frame_gold.png", 200],
	["Flowers", "res://assets/shop/frame_flowers.png", 250],
	["Ice", "res://assets/shop/frame_ice.png", 350],
	["Crown", "res://assets/shop/frame_crown.png", 450],
	["Fire", "res://assets/shop/frame_fire.png", 500],
	["Rainbow", "res://assets/shop/frame_rainbow.png", 600],
	["Hearts", "res://assets/shop2/frame_hearts.png", 250],
	["Stars", "res://assets/shop2/frame_stars.png", 300],
	["Leaves", "res://assets/shop2/frame_leaves.png", 300],
	["Ocean", "res://assets/shop2/frame_ocean.png", 400],
	["Neon", "res://assets/shop2/frame_neon.png", 550],
	["Dragon", "res://assets/shop2/frame_dragon.png", 650],
]
## The frame is this many times the portrait's diameter, so its hole fits the portrait.
const SCALE := 1.42
static var _textures := {}


## Frames whose art is in this build.
static func count() -> int:
	var found := 0
	for entry: Array in LIST:
		if not ResourceLoader.exists(entry[1]):
			break
		found += 1
	return found


static func frame_name(index: int) -> String:
	return LIST[clampi(index, 0, LIST.size() - 1)][0]


static func price(index: int) -> int:
	return int(LIST[clampi(index, 0, LIST.size() - 1)][2])


static func owns(index: int) -> bool:
	return index >= 0 and index < count() and bool(SaveData.value("shop", "frame_%d" % index, false))


## The frame in use, or -1 for none (also when the saved one is not owned).
static func chosen() -> int:
	var pick := int(SaveData.value("prefs", "frame", -1))
	return pick if owns(pick) else -1


static func choose(index: int) -> void:
	if index == -1 or owns(index):
		SaveData.store("prefs", "frame", index)


static func texture(index: int) -> Texture2D:
	if not _textures.has(index):
		_textures[index] = load(LIST[index][1])
	return _textures[index]


## Add frame index (default: the one in use; -1 means none) around a round portrait
## of the given diameter. The frame is a child of the portrait that ignores the
## mouse and spills outside it, so leave about 0.21 x diameter of room on each side.
static func decorate(portrait: Control, diameter: float, index := -2) -> void:
	var pick := chosen() if index == -2 else index
	if pick < 0 or pick >= count():
		return
	# A plain Control holder: the portrait's PanelContainer resizes its direct children.
	var holder := Control.new()
	holder.name = "FrameHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(holder)
	var ring := TextureRect.new()
	ring.name = "Frame"
	ring.texture = texture(pick)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(ring)
	var side := diameter * SCALE
	ring.set_anchors_preset(Control.PRESET_CENTER)
	ring.offset_left = -side * 0.5
	ring.offset_right = side * 0.5
	ring.offset_top = -side * 0.5
	ring.offset_bottom = side * 0.5


## Your own portrait with your chosen frame.
static func my_portrait(diameter: float) -> Control:
	var portrait: Control = load("res://network/scoreboard.gd").round_portrait(Profile.face(), diameter)
	decorate(portrait, diameter)
	if load("res://ui/event.gd").hat_on():
		load("res://ui/event.gd").add_hat(portrait, diameter)
	return portrait
