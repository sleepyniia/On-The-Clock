extends "res://scripts/minigame.gd"
## Timing: everybody blinks at their own rhythm. Snap when all eyes are open.

var faces: Array = []  # {period, closed, phase, col}

const COLORS := [Color(0.7, 0.25, 0.3), Color(0.25, 0.5, 0.7), Color(0.85, 0.65, 0.2), Color(0.4, 0.6, 0.35)]


func _init() -> void:
	super._init()
	title = "THE BLINKING CURSE"
	brief = "The whole entourage. Nobody can stop blinking."
	hint = "Space / Click when EVERY eye is open"


func _reset() -> void:
	faces.clear()
	var n := randi_range(3, 4)
	for i in n:
		var period := randf_range(1.5, 2.6)
		faces.append({
			"period": period,
			"closed": randf_range(0.25, 0.4),
			"phase": randf() * period,
			"col": COLORS[i],
		})


## Returns {open: bool, margin: float} for a face at the current time.
func _face_state(f: Dictionary) -> Dictionary:
	var ph := fmod(t + f.phase, f.period)
	if ph <= f.closed:
		return {"open": false, "margin": 0.0}
	return {"open": true, "margin": minf(ph - f.closed, f.period - ph)}


func evaluate() -> int:
	var margin := 99.0
	for f in faces:
		var s := _face_state(f)
		if not s.open:
			return 0
		margin = minf(margin, s.margin)
	return 2 if margin >= 0.12 else 1


func label_for(q: int) -> String:
	return ["Blinked!", "Someone's squinting.", "Eyes wide open!"][q]


func _draw() -> void:
	draw_backdrop()
	var n := faces.size()
	for i in n:
		var f: Dictionary = faces[i]
		var x := size.x * float(i + 1) / float(n + 1)
		draw_person(Vector2(x, size.y * 0.52), 2.0, f.col, 1.0, _face_state(f).open)
