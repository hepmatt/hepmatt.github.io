class_name Goods
extends RefCounted
## Everything the shop has: what it costs, and how it looks. A new color or
## print is one line here. A new cut needs a mesh from Blender for each person.
## Prices climb by about a third from one thing to the next, so that each place
## in Career pays for its own part of the shop: the bedroom for t-shirts, the
## bar for dress shirts, the club for jackets, the hall and the bowl for grands.

## The kinds of things, one of each in use. The first four are worn.
const SLOTS := ["Hat", "Top", "Bottom", "Shoes", "Instrument", "Finish"]
const WORN := ["Hat", "Top", "Bottom", "Shoes"]
const TWO_TONE := ["suit", "sneakers", "loafers", "dress"]  # a part of these keeps its own color

## Amounts of light that come back, not screen colors.
const COLORS := {
	"White": Vector3(0.72, 0.71, 0.68), "Charcoal": Vector3(0.035, 0.036, 0.040), "Navy": Vector3(0.030, 0.055, 0.150),
	"Sky": Vector3(0.16, 0.38, 0.60), "Red": Vector3(0.42, 0.030, 0.035), "Green": Vector3(0.035, 0.170, 0.080),
	"Mustard": Vector3(0.62, 0.33, 0.035), "Plum": Vector3(0.15, 0.026, 0.125), "Pink": Vector3(0.68, 0.24, 0.32),
	"Sand": Vector3(0.60, 0.48, 0.32), "Brown": Vector3(0.13, 0.060, 0.028), "Denim": Vector3(0.095, 0.160, 0.290),
}
## The pieces of the outfit that everything leads up to.
const VIRTUOSO := {"Hat": "Virtuoso top hat", "Top": "Virtuoso tailcoat", "Bottom": "Virtuoso trousers", "Shoes": "Virtuoso shoes"}
const PALE := Vector3(0.72, 0.70, 0.64)
const INK := Vector3(0.022, 0.022, 0.026)
const GOLD := Vector3(0.62, 0.36, 0.09)
const LEAF := Vector3(0.05, 0.24, 0.09)
const CORAL := Vector3(0.70, 0.13, 0.09)

## slot: name: {cut, price, color: the one it comes in, print, size: of the print
## in metres, ink, ink_2, trim, gloss, under: the cut of the white thing under
## it, step: the rank it asks for, see Scores.STEPS}
const STOCK := {
	"Top": {
		"Plain t-shirt": {"cut": "tee", "price": 0, "color": "Red"},
		"A-shirt": {"cut": "ashirt", "price": 0, "color": "White"},
		"Striped t-shirt": {"cut": "tee", "price": 15, "color": "White", "print": "stripes", "size": Vector2(0.08, 0.05), "ink": Vector3(0.030, 0.055, 0.150)},
		"Polka dot t-shirt": {"cut": "tee", "price": 26, "color": "Navy", "print": "dots", "size": Vector2(0.09, 0.09), "ink": PALE},
		"Music t-shirt": {"cut": "tee", "price": 32, "color": "Mustard", "print": "notes", "size": Vector2(0.24, 0.24), "ink": INK},
		"Tie-dye t-shirt": {"cut": "tee", "price": 40, "color": "White", "print": "tiedye", "size": Vector2(0.80, 0.80), "ink": Vector3(0.55, 0.08, 0.30), "ink_2": Vector3(0.05, 0.30, 0.55)},
		"Keyboard t-shirt": {"cut": "tee", "price": 50, "color": "Charcoal", "print": "keys", "size": Vector2(0.24, 1.0), "ink": PALE, "ink_2": INK},
		"Sweatshirt": {"cut": "sweat", "under": "tee", "price": 60, "color": "Green"},
		"Argyle sweater": {"cut": "sweat", "under": "tee", "price": 85, "color": "Navy", "print": "argyle", "size": Vector2(0.16, 0.16), "ink": Vector3(0.42, 0.030, 0.035), "ink_2": PALE},
		"Hibiscus shirt": {"cut": "hawaii", "price": 110, "color": "Navy", "print": "hibiscus", "size": Vector2(0.34, 0.34), "ink": CORAL, "ink_2": LEAF},
		"Sunset palm shirt": {"cut": "hawaii", "price": 140, "color": "Plum", "print": "palms", "size": Vector2(0.34, 0.34), "ink": Vector3(0.75, 0.30, 0.05), "ink_2": INK},
		"Flame shirt": {"cut": "hawaii", "price": 180, "color": "Charcoal", "print": "flames", "size": Vector2(0.42, 0.84), "ink": Vector3(0.62, 0.06, 0.015), "ink_2": Vector3(0.80, 0.42, 0.04)},
		"Dress shirt": {"cut": "shirt", "price": 160, "color": "White"},
		"Pinstripe shirt": {"cut": "shirt", "price": 220, "color": "White", "print": "pinstripe", "size": Vector2(0.08, 0.08), "ink": Vector3(0.05, 0.12, 0.34)},
		"Checked shirt": {"cut": "shirt", "price": 280, "color": "White", "print": "checked", "size": Vector2(0.05, 0.05), "ink": Vector3(0.10, 0.24, 0.50)},
		"Suit jacket": {"cut": "suit", "price": 950, "color": "Charcoal"},
		"Pinstripe jacket": {"cut": "suit", "price": 1900, "color": "Navy", "print": "pinstripe", "size": Vector2(0.10, 0.10), "ink": Vector3(0.40, 0.42, 0.46)},
		"Brocade jacket": {"cut": "suit", "price": 7500, "color": "Plum", "print": "brocade", "size": Vector2(0.20, 0.20), "ink": GOLD, "ink_2": GOLD, "gloss": 0.12},
		"Virtuoso tailcoat": {"cut": "tailcoat", "price": 120000, "gems": true, "step": 12},
	},
	"Bottom": {
		"Jeans": {"cut": "jeans", "price": 0, "color": "Denim"},
		"Gym shorts": {"cut": "shorts", "price": 0, "color": "Navy", "gloss": 0.12},
		"Board shorts": {"cut": "shorts", "price": 34, "color": "Sky", "print": "hibiscus", "size": Vector2(0.30, 0.30), "ink": PALE, "ink_2": Vector3(0.05, 0.16, 0.34)},
		"Palm shorts": {"cut": "shorts", "price": 44, "color": "Mustard", "print": "palms", "size": Vector2(0.26, 0.26), "ink": CORAL, "ink_2": Vector3(0.03, 0.10, 0.08)},
		"Flame shorts": {"cut": "shorts", "price": 58, "color": "Charcoal", "print": "flames", "size": Vector2(0.30, 0.52), "ink": Vector3(0.62, 0.06, 0.015), "ink_2": Vector3(0.80, 0.42, 0.04)},
		"Dress trousers": {"cut": "trousers", "price": 210, "color": "Charcoal"},
		"Plaid trousers": {"cut": "trousers", "price": 320, "color": "Green", "print": "plaid", "size": Vector2(0.13, 0.13), "ink": Vector3(0.36, 0.030, 0.035), "ink_2": Vector3(0.60, 0.42, 0.08)},
		"Pinstripe trousers": {"cut": "trousers", "price": 480, "color": "Navy", "print": "pinstripe", "size": Vector2(0.10, 0.10), "ink": Vector3(0.40, 0.42, 0.46)},
		"Virtuoso trousers": {"cut": "trousers", "price": 40000, "gems": true, "step": 12},
	},
	"Shoes": {
		"Sneakers": {"cut": "sneakers", "price": 0, "color": "White"},
		"Flip flops": {"cut": "flipflops", "price": 30, "color": "Sand", "trim": Vector3(0.030, 0.055, 0.150)},
		"Loafers": {"cut": "loafers", "price": 240, "color": "Brown", "gloss": 0.30},
		"Dress shoes": {"cut": "dress", "price": 650, "color": "Charcoal", "gloss": 0.55},
		"Virtuoso shoes": {"cut": "dress", "price": 25000, "gems": true, "step": 12},
	},
	"Hat": {
		"Beanie": {"cut": "beanie", "price": 28, "color": "Red", "print": "knit", "size": Vector2(0.10, 0.10), "trim": Vector3(0.10, 0.10, 0.11)},
		"Cap": {"cut": "cap", "price": 36, "color": "Navy", "trim": Vector3(0.42, 0.030, 0.035)},
		"Straw hat": {"cut": "straw", "price": 65, "color": "Mustard", "print": "straw", "size": Vector2(0.05, 0.05), "trim": Vector3(0.42, 0.030, 0.035)},
		"Fedora": {"cut": "fedora", "price": 190, "color": "Charcoal", "trim": Vector3(0.20, 0.20, 0.21)},
		"Cowboy hat": {"cut": "cowboy", "price": 420, "color": "Brown", "trim": Vector3(0.05, 0.025, 0.014)},
		"Top hat": {"cut": "topper", "price": 1400, "color": "Charcoal", "trim": Vector3(0.10, 0.10, 0.11), "gloss": 0.25},
		"Virtuoso top hat": {"cut": "topper", "price": 60000, "gems": true, "step": 12},
	},
	## parts: what art/play has of it. keys: the lowest and the highest. plate: where
	## the name is, in metres along the keys, towards the strings and up, how it
	## leans back in degrees, and its size. voice: how much warmth and room the
	## sound has, see Synth. No name here belongs to a real maker.
	"Instrument": {
		"Plastio": {"price": 0, "what": "61 plastic keys on a folding stand", "parts": ["plastio"], "lacquer": false, "keys": [36, 96], "voice": 0,
			"plate": {"at": Vector3(0.33, 0.181, 0.7742), "tilt": 79.0, "size": 0.025}},
		"Yomomma": {"price": 900, "what": "A slim stage piano with all 88 keys", "parts": ["yomomma"], "lacquer": false, "keys": [21, 108], "voice": 1,
			"plate": {"at": Vector3(-0.21, 0.262, 0.7712), "tilt": 85.0, "size": 0.032}},
		"Chickenwing": {"price": 4500, "what": "An old upright that has seen things", "parts": ["chickenwing"], "lacquer": false, "keys": [21, 108], "voice": 2, "tall": true,
			"plate": {"at": Vector3(0, 0.1600, 0.818), "tilt": 5.0, "size": 0.048}},
		"Fusilli": {"price": 18000, "what": "A baby grand on twisted legs", "parts": ["fusilli"], "lacquer": true, "keys": [21, 108], "voice": 3,
			"plate": {"at": Vector3(0, 0.1645, 0.815), "tilt": 4.0, "size": 0.052}},
		"Steinerbach": {"price": 75000, "what": "The concert grand", "parts": ["steinerbach"], "lacquer": true, "keys": [21, 108], "voice": 4,
			"plate": {"at": Vector3(0, 0.1645, 0.815), "tilt": 4.0, "size": 0.052}},
		"Balding": {"price": 180000, "what": "The concert grand, with a candelabra", "parts": ["steinerbach", "candelabra"], "lacquer": true, "keys": [21, 108], "voice": 5,
			"plate": {"at": Vector3(0, 0.1645, 0.815), "tilt": 4.0, "size": 0.052}},
	},
	## The dark and the pale fibres of the wood. Paint has the same for both.
	"Finish": {
		"Black": {"price": 0, "fibres": []},
		"White": {"price": 3000, "fibres": [Vector3(0.68, 0.67, 0.63), Vector3(0.68, 0.67, 0.63)]},
		"Walnut": {"price": 6000, "fibres": [Vector3(0.016, 0.007, 0.004), Vector3(0.150, 0.066, 0.029)]},
		"Mahogany": {"price": 9000, "fibres": [Vector3(0.034, 0.004, 0.002), Vector3(0.200, 0.034, 0.014)]},
		"Red": {"price": 14000, "fibres": [Vector3(0.27, 0.006, 0.008), Vector3(0.27, 0.006, 0.008)]},
		"Midnight blue": {"price": 22000, "fibres": [Vector3(0.004, 0.011, 0.050), Vector3(0.004, 0.011, 0.050)]},
	},
}


## The way things hang on the rack: cheapest first.
static func by_price(slot: String) -> Array:
	var names: Array = STOCK[slot].keys()
	var all := names.duplicate()
	names.sort_custom(func(x, y): return [STOCK[slot][x].price, all.find(x)] < [STOCK[slot][y].price, all.find(y)])
	return names


static func has(slot: String, name_: String) -> bool:
	return STOCK[slot].has(name_)


## The entry of a thing, or {} for a name that the shop doesn't know.
static func find(name_: String) -> Dictionary:
	for slot in SLOTS:
		if STOCK[slot].has(name_):
			return STOCK[slot][name_]
	return {}


## What costs nothing belongs to everyone. owned is {name: true}.
static func owns(owned: Dictionary, name_: String) -> bool:
	return owned.has(name_) or find(name_).get("price", 1) == 0


## The color a piece is worn in: the chosen one, or the one it comes in.
static func color(look: Dictionary, name_: String) -> Vector3:
	return COLORS[look.color.get(name_, find(name_).get("color", "White"))]
