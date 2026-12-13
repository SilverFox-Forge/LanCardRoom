extends RefCounted
## The bot cast. Each bot has a name, a portrait (face index across the portrait
## sheets) and a pace: how long it thinks compared with the chosen bot speed.
## Each world of the Garden Journey has its own five residents.

const Scoreboard = preload("res://network/scoreboard.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const Friends = preload("res://ui/friends.gd")

## face 0 is the player's fox and is never a bot.
const CAST := {
	"Clover": {"face": 1, "pace": 1.0},
	"Hazel": {"face": 2, "pace": 0.9},
	"Pip": {"face": 3, "pace": 0.8},
	"Fern": {"face": 4, "pace": 1.3},
	"Moss": {"face": 5, "pace": 1.1},
	"Bramble": {"face": 6, "pace": 1.2},
	"Nibs": {"face": 7, "pace": 0.75},
	"Bandit": {"face": 8, "pace": 0.85},
	"Puddle": {"face": 9, "pace": 1.0},
	"Acorn": {"face": 10, "pace": 0.8},
	"Shelly": {"face": 11, "pace": 1.4},
	"Honey": {"face": 12, "pace": 1.15},
	"Mittens": {"face": 13, "pace": 0.95},
	"Daisy": {"face": 14, "pace": 1.0},
	"Waddle": {"face": 15, "pace": 1.1},
	"Koko": {"face": 16, "pace": 1.25},
	"Wooly": {"face": 17, "pace": 1.05},
	"Flurry": {"face": 18, "pace": 0.8},
	"Pebble": {"face": 19, "pace": 1.1},
	"Comet": {"face": 20, "pace": 0.75},
	"Juniper": {"face": 21, "pace": 0.9},
	"Ember": {"face": 22, "pace": 0.85},
	"King Howl": {"face": 23, "pace": 0.7},
}
const WORLD_CAST := [
	["Clover", "Pip", "Nibs", "Moss", "Puddle"],
	["Hazel", "Shelly", "Acorn", "Mittens", "Bandit"],
	["Fern", "Waddle", "Wooly", "Koko", "Daisy"],
	["Bramble", "Honey", "Bandit", "Fern", "Mittens"],
	["Flurry", "Pebble", "Comet", "Juniper", "Ember"],
]
const BOSS := "King Howl"
## Extra taunts for the final boss.
const BOSS_LINES := ["Bow before the crown!", "The summit is mine!", "Howl-ly unlucky!", "Is that all you have?"]
const CLASSIC := ["Clover", "Hazel", "Pip", "Fern", "Moss"]


## Bots whose portrait art is present in this build.
static func available() -> Array:
	return CAST.keys().filter(func(bot: String) -> bool: return CAST[bot].face < Scoreboard.face_count())


## The opponents for a level: its world's residents, rotated so neighbouring
## levels meet different faces.
static func for_level(level: int, count: int) -> Array:
	var world := clampi(int((level - 1) / 5.0), 0, WORLD_CAST.size() - 1)
	if level >= Levels.count() and available().has(BOSS):
		var team: Array = for_level(level - 1, count - 1).filter(func(bot: String) -> bool: return bot != BOSS)
		return [BOSS] + team.slice(0, count - 1)
	var pool: Array = WORLD_CAST[world].filter(func(bot: String) -> bool: return available().has(bot))
	if pool.size() < count:
		pool = CLASSIC.duplicate()
	var start := (level - 1) % pool.size()
	var picked := []
	for index in range(count):
		picked.append(pool[(start + index) % pool.size()])
	return picked


## A random table for quick play.
static func random(count: int) -> Array:
	var pool := available()
	pool.shuffle()
	return pool.slice(0, count)


static func face(bot: String) -> int:
	return int(CAST.get(bot, {}).get("face", 1))


static func pace(bot: String) -> float:
	return float(CAST.get(bot, {}).get("pace", 1.0))


## What bots say. Shared lines, plus one line of each bot's own for each moment.
const LINES := {
	"pair": ["Ooh, a pair!", "Got one!", "Snap!", "Lovely!", "Tidy!"],
	"safe": ["Safe and sound!", "I'm out!", "Phew, made it!", "Bye, cards!"],
	"lose": ["Oh no… the Joker!", "Not again!", "Hmph. Next time!", "Who gave me this?"],
	"tease": ["Hee hee, the Joker!", "Better luck next time!", "Ha! Gotcha!", "Oops, that's yours!"],
	"cheer": ["Go, friend, go!", "You've got this!", "I'm rooting for you!", "Nice one, pal!", "Show them how it's done!"],
}
const OWN_LINES := {
	"Clover": ["Hop hop, hooray!", "Spectacles never lie!"],
	"Hazel": ["Cap tip for that one!", "Smooth as moss."],
	"Pip": ["Ribbit-tastic!", "Leap of luck!"],
	"Fern": ["Hoo knew?", "Wise move, if I say so."],
	"Moss": ["Prickly, but nice!", "Flower power!"],
	"Bramble": ["Badger knows best.", "Cosy as a beanie."],
	"Nibs": ["Squeak! Quick paws!", "Cheese-y luck!"],
	"Bandit": ["Swiped it!", "Sneaky, sneaky."],
	"Puddle": ["Splish-splash!", "Quack-tacular!"],
	"Acorn": ["Nuts about this!", "Stashed it!"],
	"Shelly": ["Slow and steady…", "Worth the wait."],
	"Honey": ["Sweet as honey!", "Bear-y good!"],
	"Mittens": ["Purr-fect!", "Ring the bell!"],
	"Daisy": ["Blooming lovely!", "Fresh as a daisy."],
	"Waddle": ["Cool as ice!", "Waddle-waddle win!"],
	"Koko": ["Chill vibes only.", "Turn it up!"],
	"Wooly": ["Baa-rilliant!", "Soft but sharp!"],
	"Flurry": ["Silent paws, sharp claws.", "Snow problem!"],
	"Pebble": ["Rock solid!", "Chill out, friend."],
	"Comet": ["Zoom! Too fast to catch!", "Starry-eyed!"],
	"Juniper": ["Top of the mountain!", "Sure-footed!"],
	"Ember": ["Fire it up!", "A little spark of luck!"],
	"King Howl": ["A king never loses!", "Awooo! Mine!"],
}


## A line for moment ("pair", "safe", "lose", "tease", "cheer"), sometimes the bot's own.
## A friend of the player (see ui/friends.gd) now and then cheers instead of teasing or gloating.
static func line(bot: String, moment: String) -> String:
	if moment in ["tease", "pair"] and Friends.is_friend(bot) and randf() < 0.4:
		return line(bot, "cheer")
	if bot == BOSS and moment in ["pair", "safe", "tease"] and randf() < 0.45:
		return BOSS_LINES[randi_range(0, BOSS_LINES.size() - 1)]
	if moment in ["pair", "safe"] and OWN_LINES.has(bot) and randf() < 0.4:
		var own: Array = OWN_LINES[bot]
		return own[randi_range(0, own.size() - 1)]
	var pool: Array = LINES.get(moment, ["…"])
	return pool[randi_range(0, pool.size() - 1)]
