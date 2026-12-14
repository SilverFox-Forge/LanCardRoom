extends RefCounted
## Shop prices. Backs and tables that stars can unlock keep their old formulas; the shop-only
## ones have fixed prices. Frames, card faces and titles keep theirs in their own scripts.

const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const BOOSTER := 40
## Shop-only backs by index (6 to 11, then the new ones from 14).
const BACKS := {6: 300, 7: 350, 8: 400, 9: 400, 10: 450, 11: 500,
	14: 350, 15: 400, 16: 550, 17: 450, 18: 500, 19: 350}
## Shop-only tables by index (4 to 7, then Jungle and Library from 9).
const THEMES := {4: 700, 5: 750, 6: 850, 7: 900, 9: 800, 10: 900}


static func back(index: int) -> int:
	if BACKS.has(index):
		return BACKS[index]
	return 100 + 60 * index if index < CardArt.STAR_BACKS else 500


static func theme(index: int) -> int:
	if THEMES.has(index):
		return THEMES[index]
	return 250 * index if index < Themes.STAR_THEMES else 900
