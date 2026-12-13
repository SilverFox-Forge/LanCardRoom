extends Control
## The shop: spend coins on card backs, table themes and boosters.
## Items you own can be put in use here too.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")
const Frame = preload("res://ui/page_frame.gd")
const SaveData = preload("res://ui/save_data.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
const MENU := "res://main_menu.tscn"
const BOOSTER_PRICE := 40
const THUMB := Vector2(120, 68)

var _body: VBoxContainer
var _coins: Label


static func back_price(index: int) -> int:
	return 100 + 60 * index


static func theme_price(index: int) -> int:
	return 250 * index


func _ready() -> void:
	var frame := Frame.build(self, "Shop", func() -> void: get_tree().change_scene_to_file(MENU))
	_body = frame.body
	_coins = frame.coins
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	_build_backs()
	_build_themes()
	_build_boosters()
	_body.add_child(Style.label("Earn coins by finishing any game. The daily challenge pays most.", 14, Style.SOFT_GOLD))


func _build_backs() -> void:
	var box := Frame.section(_body, "Card backs", "Stars still unlock backs for free. Buy one to get it sooner.")
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 10)
	box.add_child(row)
	for index in range(CardArt.back_count()):
		var art := CardArt.back(Vector2(64, 96), index)
		art.custom_minimum_size = Vector2(64, 96)
		var owned := CardArt.owns_back(index)
		var used := owned and CardArt.chosen_back() == index
		row.add_child(_item(art, CardArt.BACK_NAMES[index], owned, used, back_price(index),
			_buy.bind("back_%d" % index, back_price(index)), _use.bind("card_back", index)))


func _build_themes() -> void:
	var box := Frame.section(_body, "Table themes", "Changes the table in every game.")
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 10)
	box.add_child(row)
	for index in range(Themes.count()):
		var thumb := TextureRect.new()
		thumb.texture = Themes.texture(index)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.custom_minimum_size = THUMB
		var owned := Themes.owns(index)
		var used := owned and Themes.chosen() == index
		row.add_child(_item(thumb, Themes.theme_name(index), owned, used, theme_price(index),
			_buy.bind("theme_%d" % index, theme_price(index)), _use.bind("table_theme", index)))


func _build_boosters() -> void:
	var box := Frame.section(_body, "Boosters", "Use them on your turn in Garden Journey levels.")
	for kind: String in Boosters.KINDS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		box.add_child(line)
		var name := Style.label("%s %s  ×%d" % [Boosters.ICONS[kind], Boosters.NAMES[kind], Boosters.count(kind)], 18)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(name)
		var buy := Style.button("Buy  " + Coins.text(BOOSTER_PRICE), _buy_booster.bind(kind), true)
		buy.custom_minimum_size = Vector2(130, 44)
		buy.disabled = Coins.balance() < BOOSTER_PRICE
		line.add_child(buy)


## One shop tile: the picture, its name, and Buy, Use or In use.
func _item(art: Control, title: String, owned: bool, used: bool, price: int, buy: Callable, use: Callable) -> VBoxContainer:
	var item := VBoxContainer.new()
	item.add_theme_constant_override("separation", 4)
	item.custom_minimum_size.x = 132
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(132, 100)
	holder.add_child(art)
	item.add_child(holder)
	var caption := Style.label(title, 14, Style.CREAM)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_child(caption)
	var button: Button
	if used:
		button = Style.button("✓ In use", func() -> void: pass)
		button.disabled = true
	elif owned:
		button = Style.button("Use", use)
	else:
		button = Style.button(Coins.text(price), buy, true)
		button.disabled = Coins.balance() < price
	button.custom_minimum_size = Vector2(0, 42)
	item.add_child(button)
	return item


func _buy(key: String, price: int) -> void:
	if not Coins.spend(price):
		return
	SaveData.store("shop", key, true)
	Sfx.play("unlock")
	load("res://ui/achievements.gd").check_all()
	_build()


func _use(pref: String, index: int) -> void:
	if pref == "table_theme":
		Themes.choose(index)
	else:
		SaveData.store("prefs", pref, index)
	Sfx.play("tap")
	_build()


func _buy_booster(kind: String) -> void:
	if not Coins.spend(BOOSTER_PRICE):
		return
	Boosters.add(kind)
	Sfx.play("unlock")
	_build()
