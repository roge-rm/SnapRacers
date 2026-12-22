class_name StatLines
extends RefCounted

## A kart's stats as the garage writes them, and how two karts' stats differ.
## Changes are between the rounded numbers, so what's shown adds up.

## A stat's name, its number's format, its unit, how many decimals it has, and
## whether more of it is better (1), worse (-1) or neither (0).
const LINES := {
	"speed": ["Top speed", "%d", " km/h", 0, 1],
	"pull": ["Pull", "%.2f", " g", 2, 1],
	"cornering": ["Cornering", "%.2f", " g", 2, 1],
	"control": ["Control", "%d", "%", 0, 1],
	"offroad": ["Off-road grip", "%+d", "%", 0, 1],
	"weight": ["Weight", "%d", " kg", 0, 0],
	"power": ["Power", "%.1f", " kW", 1, 1],
	"thrust": ["Thrust", "%d", " N", 0, 1],
	"drag": ["Drag", "%.2f", " m²", 2, -1],
	"wheels": ["Wheels", "%d", "", 0, 0],
	"wing": ["Wing", "%.2f", " m²", 2, 0],
}
## The ones on the chip.
const MAIN: Array[String] = ["speed", "pull", "weight"]
## Left out of the card at zero.
const EXTRAS: Array[String] = ["thrust", "wing"]


## Each stat's number, rounded the way it's written.
static func numbers(stats: KartStats) -> Dictionary:
	var out := {
		"speed": stats.top_speed() * 3.6, "pull": stats.pull(), "cornering": stats.cornering(),
		"control": stats.control * 100.0, "offroad": stats.offroad * 100.0, "weight": stats.mass,
		"power": stats.power / 1000.0, "thrust": stats.thrust, "drag": stats.drag_area,
		"wheels": stats.wheels.size(), "wing": stats.lift_area,
	}
	for key: String in out:
		out[key] = snappedf(out[key], pow(10.0, -LINES[key][3]))
	return out


## A stat as written, like "102 km/h".
static func written(key: String, number: float) -> String:
	return LINES[key][1] % number + LINES[key][2]


## How far each stat that's different goes up or down, by key.
static func changes(before: KartStats, after: KartStats) -> Dictionary:
	var out := {}
	var was := numbers(before)
	var now := numbers(after)
	for key: String in was:
		var by := snappedf(now[key] - was[key], pow(10.0, -LINES[key][3]))
		if not is_zero_approx(by):
			out[key] = by
	return out


## A change as written, like "+4 km/h" or "-0.05 g".
static func change_text(key: String, by: float) -> String:
	return ("%%+.%df" % LINES[key][3]) % by + LINES[key][2]


## 1 when a change makes the kart better, -1 when it's worse, 0 for neither.
static func better(key: String, by: float) -> int:
	return int(signf(by)) * int(LINES[key][4])


## The card's text, with any changes after their numbers.
static func card(stats: Dictionary, changed := {}) -> String:
	var out := PackedStringArray()
	for key: String in LINES:
		if key in EXTRAS and stats[key] <= 0.0 and not changed.has(key):
			continue
		var line := "%s  %s" % [LINES[key][0], written(key, stats[key])]
		if changed.has(key):
			line += "  (%s)" % change_text(key, changed[key])
		out.append(line)
	return "\n".join(out)
