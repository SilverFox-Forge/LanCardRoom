extends RefCounted
## Journey bosses: who waits at each boss level, their signature tricks and their intro line.
## Data only. The tricks themselves live in one small helper per game (games/<game>/*_boss.gd,
## all extending games/journey/boss.gd); every trick is announced in a bubble when it fires.
## A boss sits at seat 1 ("first") or at the last seat ("last"): Old Maid's Sneak Peek needs the
## boss to draw from you (the last seat), Shuffle Storm needs you to draw from it (seat 1).

## game -> level -> [bot name, tricks]
const LEVELS := {
	"old_maid": {
		5: ["Bandit", ["shuffle"]], 10: ["Ember", ["peek"]], 15: ["Ember", ["peek"]],
		20: ["Bandit", ["shuffle"]], 25: ["King Howl", ["peek"]],
	},
	"eights": {5: ["Comet", ["tax"]], 10: ["Ember", ["wild"]], 15: ["King Howl", ["wild", "tax"]]},
	"fish": {5: ["Juniper", ["double"]], 10: ["Pebble", ["deep"]], 15: ["King Howl", ["double", "deep"]]},
	"murlan": {5: ["Ember", ["bomb"]], 10: ["Comet", ["bait"]], 15: ["King Howl", ["bomb", "bait"]]},
	# Blackjack bosses deal instead of sitting at the table (games/blackjack/bj_levels.gd).
	"blackjack": {5: ["Bandit", ["push22"]], 10: ["Ember", ["h17"]], 15: ["King Howl", ["h17", "push22"]]},
}
## trick -> [badge, explanation with {name}, seat]
const TRICKS := {
	"shuffle": ["🔀 Shuffle Storm", "Twice per round, {name} reshuffles their hand right before you draw from it.", "first"],
	"peek": ["👀 Sneak Peek", "Once per round, {name} peeks at the card they reach for in your hand, and dodges the Joker.", "last"],
	"tax": ["☄️ Meteor Tax", "Once per round, when you are down to 4 cards, {name}'s play makes you draw 1.", "first"],
	"wild": ["🔥 Wildfire", "Once per round, {name} may play any card as if it were an 8 and pick the suit.", "first"],
	"double": ["🎣 Double Cast", "Once per round, after a \"Go fish!\", {name} asks again.", "first"],
	"deep": ["🌊 Deep Dive", "Once per round, when {name} goes fishing, they catch 2 cards.", "first"],
	"bomb": ["💣 Bomb Bag", "{name} starts every round holding a bomb.", "first"],
	"bait": ["😏 Bait & Bomb", "{name} hides a bomb, passes once to bait you, then bombs the next play.", "first"],
	"h17": ["👑 Soft 17", "Dealer {name} hits soft 17 instead of standing.", "first"],
	"push22": ["😏 Twenty-Two", "When dealer {name} busts with exactly 22, every hand still standing pushes (blackjacks still pay).", "first"],
}
## game -> bot name -> intro line, said in a bubble at the start of the level.
const INTROS := {
	"old_maid": {
		"Bandit": "Now you see my cards… now you don't! Twice a round!",
		"Ember": "I'll take a tiny peek. Just one, promise!",
		"King Howl": "I always know where the Joker is… once per round!",
	},
	"eights": {
		"Comet": "When you're nearly out, a meteor lands on you!",
		"Ember": "Any card can burn wild when I say so!",
		"King Howl": "Wild cards AND meteors. Bow to the crown!",
	},
	"fish": {
		"Juniper": "Missed? I just cast again!",
		"Pebble": "I dive deep. Two cards in one catch!",
		"King Howl": "I fish twice and dive deep. The sea is mine!",
	},
	"murlan": {
		"Ember": "I never leave home without a bomb. 💣",
		"Comet": "I'll pass… and then you'll see. 😏",
		"King Howl": "A bomb in my paw and a trap in my head!",
	},
	"blackjack": {
		"Bandit": "Bust on 22? Not me. That's a push!",
		"Ember": "Soft 17 makes me hungry. I hit it!",
		"King Howl": "I hit soft 17, and 22 saves me. The house always wins!",
	},
}


## {name, tricks, game} for a boss level, or {} when the level has no boss.
static func boss(game: String, level: int) -> Dictionary:
	var row: Array = LEVELS.get(game, {}).get(level, [])
	if row.is_empty():
		return {}
	var tricks: Array = row[1]
	return {"name": row[0], "tricks": tricks.duplicate(), "game": game}


## The level's opponents with its boss in the boss's seat: the same number of bots.
static func place(game: String, level: int, names: Array) -> Array:
	var info := boss(game, level)
	if info.is_empty() or names.is_empty():
		return names
	var out := names.duplicate()
	out.erase(info.name)
	out = out.slice(0, names.size() - 1)
	if seat_of(info) == "last":
		out.append(info.name)
	else:
		out.insert(0, info.name)
	return out


static func seat_of(info: Dictionary) -> String:
	for trick: String in info.get("tricks", []):
		if TRICKS[trick][2] == "last":
			return "last"
	return "first"


static func intro(game: String, name: String) -> String:
	return String(INTROS.get(game, {}).get(name, "Let's see what you've got!"))


## One line per trick for the level card: "👀 Sneak Peek: Once per round, Ember peeks…".
static func card_lines(game: String, level: int) -> Array[String]:
	var lines: Array[String] = []
	var info := boss(game, level)
	for trick: String in info.get("tricks", []):
		lines.append("%s: %s" % [TRICKS[trick][0], String(TRICKS[trick][1]).replace("{name}", info.name)])
	return lines
