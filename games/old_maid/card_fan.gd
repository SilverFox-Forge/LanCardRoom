extends Container
## Lay cards over one another while leaving a selectable edge on every card.

@export var card_size := Vector2(92, 112)
@export var spacing := 36.0
@export var tilt := 0.0
@export var sweep := 5.0
@export var arc_height := 2.0
@export var slope := 0.0


func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN:
		return

	var count := get_child_count()
	if count == 0:
		return

	var step := minf(spacing, maxf(1.0, size.x - card_size.x - 16.0) / maxf(1.0, count - 1))
	var midpoint := (count - 1) / 2.0
	for index in range(count):
		var card := get_child(index) as Control
		var relative := index - midpoint
		var fraction := relative / maxf(1.0, midpoint)
		var offset := Vector2(relative * step, absf(fraction) * arc_height + relative * step * slope)
		var origin := (size - card_size) * 0.5 + offset
		fit_child_in_rect(card, Rect2(origin, card_size))
		card.pivot_offset = card_size * 0.5
		card.rotation_degrees = tilt + fraction * sweep
