extends "res://scripts/minigame.gd"
## Timing: everybody blinks on their own rhythm, but they squint and dip right before.
## SMILE! (E / Right-Click) forces one blinker to look up with eyes open for 1s.
## Rarely, everyone strikes a golden pose: snap it for a jackpot.

const TELL := 0.38        # seconds of squint + head dip before a blink
const SMILE_CD := 3.0
const SMILE_HOLD := 1.0
const GOLDEN_HOLD := 1.2
const GOLDEN_TIME := 5.0
const STACY_DRESS := Color(0.56, 0.76, 0.97)
## The other guests (at most 3 are needed). Each look is used once per round.
const GUEST_LOOKS := [
	{"outfit": "tux", "col": Color(0.99, 0.97, 0.95)},       # party hat, suspenders and a bow tie
	{"outfit": "stripes", "col": Color(0.97, 0.94, 0.86)},   # striped tee, round glasses, curly hair
	{"outfit": "disco", "col": Color(0.74, 0.26, 0.52)},     # sequin suit and an afro
]

var faces: Array = []  # {period, closed, phase, col, forced}
var smile_cd := 0.0
var golden_left := 0.0
var golden_cd := 6.0
var was_all_open := false
var pops: Array = []      # "Smile!" bubbles {pos, age}
var confetti: Array = []  # {pos, vel, col, age}
var _why := ""


func _init() -> void:
	super._init()
	set_background("res://assets/party_background.png", Vector4(16, 22, 16, 2), 0.7)
	title = "THE BLINKING CURSE"
	tips = ["Snap only when every eye is open.", "A squint and a head dip means a blink is coming.", "E or Right-Click: Smile! makes someone look up (3s cooldown).", "A golden pose with confetti is a jackpot (+5s)."]
	brief = "The whole entourage. Nobody can stop blinking. Watch for the squint!"
	hint = "Space / Click when EVERY eye is open  ·  E / Right-Click: SMILE! (cooldown)"


func _reset() -> void:
	faces.clear()
	pops.clear()
	confetti.clear()
	var n := randi_range(3, 4)
	# One guest is always Party Animal Stacy (in her dress); the rest get a different outfit each,
	# shuffled every round, so nobody ever matches anybody else.
	var looks := GUEST_LOOKS.duplicate()
	looks.shuffle()
	var stacy_at := randi() % n
	var li := 0
	for i in n:
		var period := randf_range(1.5, 2.6)
		var is_stacy := i == stacy_at
		var look: Dictionary = {"outfit": "stacy", "col": STACY_DRESS} if is_stacy else looks[li]
		if not is_stacy:
			li += 1
		faces.append({
			"period": period,
			"closed": randf_range(0.25, 0.4),
			"phase": randf() * period,
			"col": look.col,
			"outfit": look.outfit,
			"forced": 0.0,
		})
	smile_cd = 0.0
	golden_left = 0.0
	golden_cd = randf_range(5.0, 9.0)
	was_all_open = false


func _face_pos(i: int) -> Vector2:
	return Vector2(size.x * float(i + 1) / float(faces.size() + 1), size.y * 0.52)


## mode: "closed" | "tell" | "open" | "smile" | "golden"
func _face_state(f: Dictionary) -> Dictionary:
	if golden_left > 0.0:
		return {"mode": "golden", "open": true, "margin": 1.0, "until": 99.0}
	if f.forced > 0.0:
		return {"mode": "smile", "open": true, "margin": 1.0, "until": 99.0}
	var ph := fmod(t + f.phase, f.period)
	if ph <= f.closed:
		return {"mode": "closed", "open": false, "margin": 0.0, "until": 0.0}
	var until: float = f.period - ph
	return {"mode": "tell" if until < TELL else "open", "open": true,
		"margin": minf(ph - f.closed, until), "until": until}


func _tick(delta: float) -> void:
	smile_cd = maxf(0.0, smile_cd - delta)
	golden_cd -= delta
	if golden_left > 0.0:
		golden_left -= delta
	for f in faces:
		f.forced = maxf(0.0, f.forced - delta)
	# golden pose: only starts at a moment when every eye is comfortably open
	var all_open := golden_left <= 0.0
	for f in faces:
		var s := _face_state(f)
		if not (s.open and s.margin >= 0.25):
			all_open = false
	if all_open and not was_all_open and golden_cd <= 0.0 and randf() < 0.5:
		golden_left = GOLDEN_HOLD
		golden_cd = randf_range(8.0, 14.0)
		for i in 40:
			confetti.append({"pos": Vector2(randf_range(0.0, size.x), -10.0), "vel": Vector2(randf_range(-40.0, 40.0), randf_range(120.0, 320.0)),
				"col": Color.from_hsv(randf(), 0.8, 1.0), "age": 0.0})
		sfx.emit("pop")
	was_all_open = all_open
	for p in pops:
		p.age += delta
	pops = pops.filter(func(p): return p.age < 0.7)
	for c in confetti:
		c.age += delta
		c.pos += c.vel * delta
	confetti = confetti.filter(func(c): return c.age < 2.0)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		_smile()


func _smile() -> void:
	if smile_cd > 0.0 or golden_left > 0.0:
		return
	# target whoever is blinking now, or will blink soonest
	var best := -1
	var best_until := 99.0
	for i in faces.size():
		if faces[i].forced > 0.0:
			continue
		var s := _face_state(faces[i])
		var u: float = s.until
		if u < best_until:
			best_until = u
			best = i
	if best < 0:
		return
	faces[best].forced = SMILE_HOLD
	smile_cd = SMILE_CD
	pops.append({"pos": _face_pos(best) + Vector2(0, -120), "age": 0.0})
	sfx.emit("squeak")


func evaluate() -> int:
	bonus_time = 0.0
	bonus_text = ""
	score_bonus = 0
	_why = ""
	var margin := 99.0
	for f in faces:
		var s := _face_state(f)
		if not s.open:
			_why = "blink"
			return 0
		margin = minf(margin, s.margin)
	if golden_left > 0.0:
		_why = "golden"
		bonus_time = GOLDEN_TIME
		bonus_text = "GOLDEN POSE!"
		score_bonus = 150
		return 2
	return 2 if margin >= 0.12 else 1


func label_for(q: int) -> String:
	if _why == "golden":
		return "GOLDEN POSE!"
	if _why == "blink":
		return "Blinked!"
	return ["Blinked!", "Someone's squinting.", "Eyes wide open!"][q]


func _draw() -> void:
	draw_backdrop()
	var golden := golden_left > 0.0
	if golden:
		var a := clampf(golden_left / GOLDEN_HOLD, 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.85, 0.2, 0.22 * a))
	for i in faces.size():
		var f: Dictionary = faces[i]
		var s := _face_state(f)
		var c := _face_pos(i)
		var eyes := 0
		var mouth := 0
		var dip := 0.0
		match s.mode:
			"closed":
				eyes = 1
				mouth = 1
			"tell":
				eyes = 2
				mouth = 1
				dip = 7.0 * (1.0 - s.until / TELL) + 3.0
			"smile":
				eyes = 3
				mouth = 2
				dip = -9.0
			"golden":
				eyes = 0
				mouth = 2
				dip = -4.0
		draw_person(c, 2.0, f.col, 1.0, eyes, mouth, dip, f.outfit)
		if golden:
			_draw_peace(c + Vector2(60, 10))
		if s.mode == "tell" and not photo_mode:
			draw_string(ThemeDB.fallback_font, c + Vector2(-20, -135), "!", HORIZONTAL_ALIGNMENT_CENTER, 40, 34, Color(1, 0.4, 0.2))
	for p in ([] if photo_mode else pops):
		var k: float = p.age / 0.7
		draw_string(ThemeDB.fallback_font, p.pos + Vector2(-80, -40.0 * k), "Smile!", HORIZONTAL_ALIGNMENT_CENTER, 160,
			int(26 + 18 * k), Color(1, 0.95, 0.4, 1.0 - k))
	for c in confetti:
		draw_rect(Rect2(c.pos, Vector2(8, 12)), c.col)
	if photo_mode:
		return
	if golden:
		draw_string(ThemeDB.fallback_font, Vector2(0, 90), "GOLDEN POSE!  SNAP IT!", HORIZONTAL_ALIGNMENT_CENTER, size.x, 40, Color(1, 0.85, 0.2))
	# smile cooldown meter
	var bar := Rect2(size.x - 250.0, size.y - 34.0, 220.0, 12.0)
	draw_rect(Rect2(bar.position - Vector2(3, 3), bar.size + Vector2(6, 6)), Color(0, 0, 0, 0.45))
	var ready := smile_cd <= 0.0
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 - smile_cd / SMILE_CD), bar.size.y)),
		Color(1, 0.9, 0.3) if ready else Color(0.6, 0.6, 0.65))
	draw_string(ThemeDB.fallback_font, bar.position + Vector2(0, -8), "SMILE!  [E / Right-Click]" if ready else "SMILE! recharging...",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.9))


func _draw_peace(p: Vector2) -> void:
	var skin := Color(0.93, 0.76, 0.62)
	draw_line(p + Vector2(0, 60), p + Vector2(0, 20), skin, 14.0)
	draw_line(p + Vector2(0, 20), p + Vector2(-12, -28), skin, 9.0)
	draw_line(p + Vector2(0, 20), p + Vector2(12, -28), skin, 9.0)
