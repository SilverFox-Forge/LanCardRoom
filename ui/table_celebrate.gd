extends RefCounted
## End-of-round celebration at a table. If you won (or are safe / came first) a confetti
## burst flies from the middle and your portrait bounces; if you lost it wobbles sadly.
## One call per show_match: TableCelebrate.check(self, view, "eights"). It reads the
## finished view, fires once per round and frees everything it adds. Effects ignore the mouse.

const COLORS := [Color("#ff5a6a"), Color("#ffd23f"), Color("#4fd1ff"), Color("#7be36b"), Color("#c58bff"), Color("#ffffff")]
const PIECES := 36
const DURATION := 2.4
const DELAY := 1.2
const GRAVITY := 900.0


## 1 you won, -1 you lost, 0 nothing to show, 2 the round is not over.
static func outcome(view: Dictionary, kind: String) -> int:
	var you := int(view.get("your_seat", -1))
	match kind:
		"maid":
			var loser := int(view.get("loser_seat", -1))
			if loser < 0:
				return 2
			return 0 if you < 0 else (-1 if loser == you else 1)
		"eights":
			var winner := int(view.get("winner_seat", -1))
			if winner < 0:
				return 2
			return 0 if you < 0 else (1 if winner == you else -1)
		"fish":
			if not bool(view.get("finished", false)):
				return 2
			return 0 if you < 0 else (1 if Array(view.get("winner_seats", [])).has(you) else -1)
		"murlan":
			if not bool(view.get("finished", false)):
				return 2
			var order: Array = view.get("finish_order", [])
			if you < 0 or order.is_empty():
				return 0
			return 1 if order[0] == you else (-1 if order[-1] == you else 0)
	return 0


static func check(host: Control, view: Dictionary, kind: String) -> void:
	var result := outcome(view, kind)
	if result == 2:
		if host.has_meta("celebrated"):
			host.remove_meta("celebrated")
		return
	if result == 0 or host.has_meta("celebrated") or not host.is_inside_tree():
		return
	host.set_meta("celebrated", true)
	host.get_tree().create_timer(DELAY).timeout.connect(func() -> void:
		if is_instance_valid(host) and host.is_inside_tree() and host.visible:
			_run(host, result))


static func _run(host: Control, result: int) -> void:
	var mine: Control = null
	for node in host.get_tree().get_nodes_in_group("my_portrait"):
		if node is Control and host.is_ancestor_of(node):
			mine = node
	if mine != null and result > 0:
		_bounce(mine)
	elif mine != null:
		_wobble(mine)
	if result > 0:
		_confetti(host)


static func _bounce(portrait: Control) -> void:
	portrait.pivot_offset = portrait.size * 0.5
	var tween := portrait.create_tween()
	tween.tween_property(portrait, "scale", Vector2(1.3, 1.3), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(portrait, "scale", Vector2(0.92, 0.92), 0.12)
	tween.tween_property(portrait, "scale", Vector2(1.18, 1.18), 0.12)
	tween.tween_property(portrait, "scale", Vector2.ONE, 0.16)


static func _wobble(portrait: Control) -> void:
	portrait.pivot_offset = portrait.size * 0.5
	var tween := portrait.create_tween()
	for step in range(5):
		tween.tween_property(portrait, "rotation_degrees", 7.0 if step % 2 == 0 else -7.0, 0.11)
	tween.tween_property(portrait, "rotation_degrees", 0.0, 0.1)


## A burst of small coloured rects thrown up from the middle, falling under gravity.
## One tween drives all pieces.
static func _confetti(host: Control) -> void:
	var layer := Control.new()
	layer.name = "Confetti"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var origin := Vector2(host.size.x * 0.5, host.size.y * 0.55)
	var pieces: Array[ColorRect] = []
	var speeds: Array[Vector2] = []
	var spins: Array[float] = []
	for index in range(PIECES):
		var piece := ColorRect.new()
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		piece.color = COLORS[index % COLORS.size()]
		piece.size = Vector2(randf_range(6.0, 10.0), randf_range(9.0, 15.0))
		piece.pivot_offset = piece.size * 0.5
		piece.position = origin
		layer.add_child(piece)
		pieces.append(piece)
		speeds.append(Vector2(randf_range(-420.0, 420.0), randf_range(-760.0, -260.0)))
		spins.append(randf_range(-540.0, 540.0))
	var tween := layer.create_tween()
	tween.tween_method(func(seconds: float) -> void:
		for index in range(pieces.size()):
			var piece := pieces[index]
			piece.position = origin + speeds[index] * seconds + Vector2(0, 0.5 * GRAVITY * seconds * seconds)
			piece.rotation_degrees = spins[index] * seconds
			piece.modulate.a = clampf((DURATION - seconds) / 0.5, 0.0, 1.0), 0.0, DURATION, DURATION)
	tween.tween_callback(layer.queue_free)
