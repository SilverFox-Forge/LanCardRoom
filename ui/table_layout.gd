extends RefCounted
## Where everything sits at a card table, for every game, player count and screen shape.
## Seats follow the felt of the table art (games/old_maid/art/sky_table.png; every theme
## shares its composition). The art is drawn "keep aspect covered", so on a wide phone the
## felt is wider than on 16:9 and the seats spread out along it instead of crowding the middle.
##
## You sit at the lower left with your hand along the bottom. Opponents go clockwise along the
## upper arc of the felt, from your left over the top to your right. Seat offset 0 is you,
## offset k the k-th seat after yours. Every point and rect is in the table's local pixels.
##
## Build one per render: Layout.new(size, players, {"hand": height of your hand strip,
## "right": width kept free right of your hand, "fan_card": base size of an opponent's card,
## "near": the seat shown at your place}).

const ART := Vector2(1672, 941)
## The felt inside the copper rim, in art pixels.
const FELT_CENTRE := Vector2(836, 494)
const FELT_RADII := Vector2(706, 354)
## Bottom of the top bar (clock, turn chip, Scores and Leave).
const TOP_BAR := 62.0
## A seat: portrait over a name tag, centred on the seat point. HAT is the room above it for a hat.
const BOX := Vector2(140, 102)
const HAT := 20.0
const GAP := 6.0
## Where the portrait's centre sits relative to the seat point.
const FACE := Vector2(0, -15)
## The reaction button, relative to your seat point: right of your portrait.
const REACT := Vector2(84, 0)
## Opponents share this many degrees of the felt's rim (by opponent count), centred on the top.
const SPANS := [0.0, 0.0, 150.0, 184.0, 204.0, 214.0]
## Longest opponent fan, before crowding shrinks it.
const FAN_LENGTH := 150.0

var size: Vector2
var players := 2
## The seat at offset 0: yours, or seat 0 for a watcher.
var near := 0
## 1.0, or less at a crowded table: opponent fans shrink by this.
var fan_scale := 1.0
var fan_card := Vector2(36, 52)
var felt_centre: Vector2
var felt_radii: Vector2
## Your hand's strip: from hand_left to hand_right, from hand_top to the bottom edge.
var hand_top: float
var hand_left: float
var hand_right: float
## Seat points by offset (0 is you).
var seats: Array[Vector2] = []
## Opponent fans by offset: {centre, rotation (degrees), length, rect}. Empty for you.
var fans: Array[Dictionary] = []
## The open felt between the seats and your hand, and its centre.
var middle: Rect2
var centre: Vector2


func _init(table_size: Vector2, player_count: int, options := {}) -> void:
	size = table_size
	players = clampi(player_count, 1, SPANS.size())
	near = int(options.get("near", 0))
	fan_scale = 1.0 if players <= 4 else 0.86
	fan_card = (Vector2(options.get("fan_card", fan_card)) * fan_scale).round()
	var art_scale := maxf(size.x / ART.x, size.y / ART.y)
	var art_origin := (size - ART * art_scale) * 0.5
	felt_centre = art_origin + FELT_CENTRE * art_scale
	felt_radii = FELT_RADII * art_scale
	hand_top = size.y - float(options.get("hand", size.y * 0.27))
	var own := Vector2(clampf(size.x * 0.075, BOX.x * 0.5 + 8.0, 140.0), minf(size.y * 0.815, size.y - BOX.y * 0.5 - 10.0))
	hand_left = own.x + REACT.x + 26.0
	hand_right = size.x - 10.0 - float(options.get("right", 0.0))
	seats = [own]
	fans = [{}]
	_place_opponents()
	_find_middle()


## A point as a fraction of the table, for anchor-based placement.
func frac(point: Vector2) -> Vector2:
	return point / size


func own() -> Vector2:
	return seats[0]


## Offset from your place of a seat number.
func offset_of(seat: int) -> int:
	return posmod(seat - near, players)


## A seat's point by seat number.
func point_of(seat: int) -> Vector2:
	return seats[offset_of(seat)]


## Rect for a bubble of size box beside an opponent (seat number), or an empty Rect2 for you
## and for keys that are not seats, so the caller keeps its own spot. Used as TableFx.placer.
func bubble_for_seat(seat: int, box: Vector2, avoid: Array = []) -> Rect2:
	if seat < 0 or seat >= players or offset_of(seat) == 0:
		return Rect2()
	return bubble_rect(offset_of(seat), box, avoid)


## Where a reaction emoji pops for a seat: beside an opponent, or fallback for you.
func emoji_point(seat: int, fallback: Vector2) -> Vector2:
	var rect := bubble_for_seat(seat, Vector2(56, 56))
	return rect.get_center() if rect.has_area() else fallback


## Portrait plus name tag (and hat room) of a seat.
func seat_rect(offset: int) -> Rect2:
	var point: Vector2 = seats[offset]
	return Rect2(point - BOX * 0.5 - Vector2(0, HAT), BOX + Vector2(0, HAT))


## Unit vector from a seat toward the middle of the table.
func inward(offset: int) -> Vector2:
	return (felt_centre - seats[offset]).normalized()


## Where an opponent's fan of count cards goes. Fan cards use fan_card; spacing is the step.
## Returns {centre, rotation, length, rect}; length is capped so it never reaches another seat.
func fan_for(offset: int, count: int, spacing: float) -> Dictionary:
	var spot: Dictionary = fans[offset].duplicate()
	if spot.is_empty():
		return spot
	var want := fan_card.x + maxf(0.0, count - 1.0) * spacing + 12.0
	spot.length = minf(want, float(spot.length))
	return spot


## The free spot for a box (a speech bubble) next to a seat: above the portrait if there is
## room under the top bar, else beside it on the open side, else below. avoid lists rects
## already taken (other bubbles). Returns the box's rect.
func bubble_rect(offset: int, box: Vector2, avoid: Array = []) -> Rect2:
	var face: Vector2 = seats[offset] + FACE
	var outward := -1.0 if face.x < felt_centre.x else 1.0
	var beside := 44.0
	var side_y := face.y - box.y * 0.5
	var tries: Array[Rect2] = [
		Rect2(Vector2(face.x - box.x * 0.5, seat_rect(offset).position.y - GAP - box.y), box),
		Rect2(Vector2(face.x + beside if outward > 0.0 else face.x - beside - box.x, side_y), box),
		Rect2(Vector2(face.x - beside - box.x if outward > 0.0 else face.x + beside, side_y), box),
		Rect2(Vector2(face.x - box.x * 0.5, seat_rect(offset).end.y + GAP), box),
	]
	# Stacked bubbles (avoid) move away from the portrait: up, or down for the one below it.
	for attempt in range(3):
		for index in range(tries.size()):
			var moved := tries[index]
			moved.position.y += attempt * (box.y + 4.0) * (1.0 if index == 3 else -1.0)
			if _free(moved, offset, avoid):
				return moved
	# No room around the seat: the top of the open felt, as near the seat as fits.
	var x := clampf(face.x - box.x * 0.5, middle.position.x, maxf(middle.position.x, middle.end.x - box.x))
	return Rect2(Vector2(x, middle.position.y), box)


func _free(rect: Rect2, own_offset: int, avoid: Array) -> bool:
	if rect.position.x < 4.0 or rect.end.x > size.x - 4.0 or rect.position.y < TOP_BAR or rect.end.y > hand_top:
		return false
	for offset in range(seats.size()):
		if offset != own_offset and rect.intersects(seat_rect(offset).grow(2.0)):
			return false
		if offset > 0 and rect.intersects(Rect2(fans[offset].rect)):
			return false
	if rect.intersects(seat_rect(own_offset).grow_individual(-30.0, 0.0, -30.0, 0.0)):
		return false
	for taken: Rect2 in avoid:
		if rect.intersects(taken):
			return false
	return true


func _place_opponents() -> void:
	var count := players - 1
	if count < 1:
		return
	var top_y := TOP_BAR + HAT + BOX.y * 0.5 + 4.0
	var radii := Vector2(felt_radii.x * 0.9, clampf(felt_centre.y - top_y, 60.0, felt_radii.y * 0.95))
	var span: float = SPANS[count]
	for index in range(count):
		var angle := 270.0 if count == 1 else 270.0 - span * 0.5 + span * index / (count - 1)
		var point := felt_centre + Vector2(cos(deg_to_rad(angle)) * radii.x, sin(deg_to_rad(angle)) * radii.y)
		point.x = clampf(point.x, BOX.x * 0.5 + 8.0, size.x - BOX.x * 0.5 - 8.0)
		point.y = maxf(point.y, top_y)
		seats.append(point)
		fans.append({})
	for offset in range(1, seats.size()):
		_place_fan(offset)
		# Keep the seat and its fan above your hand.
		var low := maxf(seat_rect(offset).end.y, Rect2(fans[offset].rect).end.y)
		var lift := low - (hand_top - GAP)
		if lift > 0.0:
			seats[offset].y -= lift
			_place_fan(offset)


## Top seats fan out beside the portrait; the others toward the middle, cards facing it.
func _place_fan(offset: int) -> void:
	var seat: Vector2 = seats[offset]
	var toward := inward(offset)
	var depth := fan_card.y + 12.0
	var length := FAN_LENGTH * fan_scale
	var spot := {}
	if absf(toward.x) < 0.5 and toward.y > 0.0:
		var side := 1.0 if seat.x <= felt_centre.x + 1.0 else -1.0
		# Never reach past the next seat on that side.
		for other in range(1, seats.size()):
			if other != offset and signf(seats[other].x - seat.x) == side and absf(seats[other].y - seat.y) < BOX.y:
				length = minf(length, absf(seats[other].x - seat.x) - BOX.x - GAP * 2.0)
		length = maxf(length, fan_card.x + 24.0)
		spot.centre = seat + Vector2(side * (BOX.x * 0.5 + GAP + length * 0.5), FACE.y + 6.0)
		spot.rotation = side * 6.0
		spot.length = length
	else:
		if absf(toward.y) < 0.5:
			length = minf(length, 124.0 * fan_scale)
		var reach := minf(BOX.x * 0.5 / maxf(absf(toward.x), 0.01), BOX.y * 0.5 / maxf(absf(toward.y), 0.01))
		spot.centre = seat + FACE * 0.5 + toward * (reach + GAP + depth * 0.5)
		spot.rotation = rad_to_deg(toward.angle()) + 90.0
		spot.length = length
	var turn := deg_to_rad(float(spot.rotation))
	var half := Vector2(absf(cos(turn)) * length + absf(sin(turn)) * depth, absf(sin(turn)) * length + absf(cos(turn)) * depth) * 0.5
	spot.rect = Rect2(Vector2(spot.centre) - half, half * 2.0)
	fans[offset] = spot


## The open felt: below everything along the top, above your hand, between the side seats.
func _find_middle() -> void:
	var top := TOP_BAR + 8.0
	var left := 8.0
	var right := size.x - 8.0
	var mid_x := felt_centre.x
	var taken: Array[Rect2] = []
	for offset in range(1, seats.size()):
		taken.append(seat_rect(offset))
		taken.append(Rect2(fans[offset].rect))
	for rect in taken:
		if rect.position.x < mid_x + 150.0 and rect.end.x > mid_x - 150.0:
			top = maxf(top, rect.end.y + GAP)
	for rect in taken:
		if rect.end.y <= top + 20.0:
			continue
		if rect.get_center().x < mid_x:
			left = maxf(left, rect.end.x + GAP)
		else:
			right = minf(right, rect.position.x - GAP)
	middle = Rect2(left, top, maxf(80.0, right - left), maxf(60.0, hand_top - GAP - top))
	centre = Vector2(clampf(mid_x, middle.position.x, middle.end.x), middle.get_center().y)
