extends Control
## The Garden Pass page: this month's 20 tiers, filled by XP, with free rewards to claim.
## See ui/garden_pass.gd.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")
const Frame = preload("res://ui/page_frame.gd")
const Pass = preload("res://ui/garden_pass.gd")
const BACK := "res://ui/rewards_screen.tscn"

var _body: VBoxContainer
var _coins: Label


func _ready() -> void:
	var frame := Frame.build(self, "Garden Pass", func() -> void: get_tree().change_scene_to_file(BACK))
	_body = frame.body
	_coins = frame.coins
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	var tier := Pass.tier()
	var box := Frame.section(_body, Pass.season_name(), "Earn XP by playing to climb the tiers. Every reward is free. A new pass starts each month.")
	var into := Pass.xp() - tier * Pass.XP_PER_TIER if tier < Pass.TIERS else Pass.XP_PER_TIER
	var bar := ProgressBar.new()
	bar.max_value = Pass.XP_PER_TIER
	bar.value = into
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.add_theme_stylebox_override("background", Style.trim(Color("#0b1626"), Style.TEAL_EDGE, 7, 0))
	bar.add_theme_stylebox_override("fill", Style.trim(Style.GOLD, Style.GOLD, 7, 0))
	box.add_child(bar)
	box.add_child(Style.label("Tier %d of %d  ·  %d / %d XP to the next" % [tier, Pass.TIERS, into if tier < Pass.TIERS else Pass.XP_PER_TIER, Pass.XP_PER_TIER], 15, Style.CREAM))
	var waiting := Pass.claimable()
	var claim := Style.button("Claim %d reward%s" % [waiting, "" if waiting == 1 else "s"] if waiting > 0 else "Nothing to claim yet", _claim_all, true)
	claim.disabled = waiting < 1
	claim.custom_minimum_size = Vector2(0, 50)
	box.add_child(claim)
	var list := Frame.section(_body, "Rewards")
	for at in range(1, Pass.TIERS + 1):
		list.add_child(_row(at, tier))


func _row(at: int, tier: int) -> Control:
	var done := at <= Pass.claimed()
	var reached := at <= tier
	var panel := PanelContainer.new()
	var edge := Style.SAFE if done else (Style.GOLD if reached else Style.TEAL_EDGE)
	panel.add_theme_stylebox_override("panel", Style.trim(Color(0.05, 0.1, 0.18, 0.9), edge, 10, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var number := Style.label("%d" % at, 18, Style.GOLD if reached else Style.SOFT_GOLD)
	number.custom_minimum_size.x = 34
	row.add_child(number)
	var text := Style.label(Pass.reward_text(Pass.reward_for(at)), 15, Style.CREAM)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(text)
	row.add_child(Style.label("✓" if done else ("🎁" if reached else "🔒"), 20))
	if not reached:
		panel.modulate = Color(1, 1, 1, 0.7)
	return panel


func _claim_all() -> void:
	var paid := Pass.claim_all()
	if paid.is_empty():
		return
	Sfx.play("unlock")
	Toast.say("Garden Pass: %d reward%s claimed!" % [paid.size(), "" if paid.size() == 1 else "s"])
	_build()
