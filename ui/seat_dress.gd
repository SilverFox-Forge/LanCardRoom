extends RefCounted
## Dresses a seat portrait at a table: your own seat gets your avatar frame and Santa hat
## (frames are not synced over LAN), and during the Winter Festival everyone else wears a
## Santa hat. Call it after the portrait was added to its seat column:
## SeatDress.seat(rim, diameter, seat == your_seat). Your portrait joins the group
## "my_portrait" so TableCelebrate can find it.

const Frames = preload("res://ui/frames.gd")
const Event = preload("res://ui/event.gd")


static func seat(rim: Control, diameter: float, you: bool) -> void:
	if you:
		Frames.decorate(rim, diameter)
		if Event.hat_on():
			Event.add_hat(rim, diameter)
		rim.add_to_group("my_portrait")
		# The ring spills below the portrait; keep it off the name badge.
		var column := rim.get_parent() as BoxContainer
		if column != null and Frames.chosen() >= 0:
			column.add_theme_constant_override("separation", 12)
	elif Event.active():
		Event.add_hat(rim, diameter)
