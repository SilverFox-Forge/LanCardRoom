extends RefCounted
## A tiny depth-first solver shared by every puzzle type. A "module" is one of the
## puzzle_*.gd scripts: it provides static moves(p, s), apply(p, s, move) -> {state, log},
## status(p, s) -> "playing" | "won" | "lost" and key(s) -> String.


## The moves that win from state s, or null when there is no way to win.
static func solve(mod: Variant, p: Dictionary, s: Dictionary) -> Variant:
	return _dfs(mod, p, s, {})


## How many winning move sequences there are from s (counting stops at cap).
static func count(mod: Variant, p: Dictionary, s: Dictionary, cap: int) -> int:
	var total := [0]
	_count(mod, p, s, cap, total)
	return total[0]


static func _dfs(mod: Variant, p: Dictionary, s: Dictionary, dead: Dictionary) -> Variant:
	var status: String = mod.status(p, s)
	if status == "won":
		return []
	if status == "lost":
		return null
	var key: String = mod.key(s)
	if dead.has(key):
		return null
	for move: Dictionary in mod.moves(p, s):
		var after: Dictionary = mod.apply(p, s, move)
		var rest: Variant = _dfs(mod, p, after.state, dead)
		if rest != null:
			var line: Array = [move]
			line.append_array(rest)
			return line
	dead[key] = true
	return null


static func _count(mod: Variant, p: Dictionary, s: Dictionary, cap: int, total: Array) -> void:
	if total[0] >= cap:
		return
	var status: String = mod.status(p, s)
	if status == "won":
		total[0] += 1
		return
	if status == "lost":
		return
	for move: Dictionary in mod.moves(p, s):
		var after: Dictionary = mod.apply(p, s, move)
		_count(mod, p, after.state, cap, total)
		if total[0] >= cap:
			return
