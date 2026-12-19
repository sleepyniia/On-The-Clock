extends "res://scripts/minigame.gd"
## Reaction: shoo pigeons (1 click) and tourists (2-3 clicks), leave the golden butterfly,
## and snap a clear frame before the subjects run out of patience.

const PATIENCE_TIME := 16.0
const GRUMPY_AT := 0.3
const BUTTERFLY_TIME := 4.0

var critters: Array = []  # {type, pos, vel, hp, max_hp, hit_t, ph}
var bits: Array = []      # particles {pos, vel, age, life, kind}
var spawn_timer := 0.0
var butterfly_cd := 4.0
var patience := 1.0
var _why := ""


func _init() -> void:
	super._init()
	set_background("res://assets/park_background.png", Vector4(2, 2, 4, 2), 0.75)
	title = "PHOTOBOMB DODGE"
	tips = ["Click a pigeon once to shoo it. Tourists take 2-3 quick clicks.", "Do not scare the golden butterfly. Snap with it in frame for +4s.", "The patience bar drains, so snap before everyone gets grumpy."]
	brief = "Pigeons and tourists everywhere. Shoo them, but spare the golden butterfly!"
	hint = "Click to shoo (tourists take 2-3 clicks)  ·  Space to snap  ·  don't scare the butterfly"
	click_snaps = false


func _reset() -> void:
	critters.clear()
	bits.clear()
	patience = 1.0
	spawn_timer = 0.6
	butterfly_cd = randf_range(3.0, 6.0)
	_spawn_pigeon(true)
	_spawn_pigeon(false)


func _has(type: String) -> bool:
	for c in critters:
		if c.type == type:
			return true
	return false


func _spawn_pigeon(inside: bool) -> void:
	var from_left := randf() < 0.5
	var speed := randf_range(240.0, 340.0) * (1.0 if from_left else -1.0)
	var x := -60.0 if from_left else size.x + 60.0
	if inside:
		x = randf_range(size.x * 0.25, size.x * 0.75)
	critters.append({"type": "pigeon", "pos": Vector2(x, randf_range(90.0, size.y - 200.0)),
		"vel": speed, "hp": 1, "max_hp": 1, "hit_t": 99.0, "ph": randf() * TAU})


func _spawn_tourist() -> void:
	var from_left := randf() < 0.5
	var speed := randf_range(70.0, 100.0) * (1.0 if from_left else -1.0)
	var hp := randi_range(2, 3)
	critters.append({"type": "tourist", "pos": Vector2(-90.0 if from_left else size.x + 90.0, randf_range(size.y * 0.42, size.y - 210.0)),
		"vel": speed, "hp": hp, "max_hp": hp, "hit_t": 99.0, "ph": randf() * TAU})


func _spawn_butterfly() -> void:
	var from_left := randf() < 0.5
	critters.append({"type": "butterfly", "pos": Vector2(-40.0 if from_left else size.x + 40.0, randf_range(150.0, size.y - 260.0)),
		"vel": randf_range(100.0, 140.0) * (1.0 if from_left else -1.0), "hp": 1, "max_hp": 1, "hit_t": 99.0,
		"ph": randf() * TAU, "base_y": 0.0})
	critters[-1].base_y = critters[-1].pos.y


func _burst(pos: Vector2, kind: String, n: int) -> void:
	for i in n:
		var a := randf() * TAU
		var sp := randf_range(60.0, 260.0)
		bits.append({"pos": pos, "vel": Vector2.from_angle(a) * sp - Vector2(0, 60), "age": 0.0,
			"life": randf_range(0.5, 0.9), "kind": kind, "rot": randf() * TAU})


func _tick(delta: float) -> void:
	patience = maxf(0.0, patience - delta / PATIENCE_TIME)
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = randf_range(0.7, 1.3)
		if randf() < 0.3 and not _has("tourist"):
			_spawn_tourist()
		else:
			_spawn_pigeon(false)
	butterfly_cd -= delta
	if butterfly_cd <= 0.0:
		butterfly_cd = randf_range(6.0, 10.0)
		if not _has("butterfly"):
			_spawn_butterfly()
	for c in critters:
		c.hit_t += delta
		match c.type:
			"pigeon":
				# twitchy: stop-and-go, jittery wingbeats
				var burst: float = 1.7 if sin(t * 5.0 + c.ph) > 0.0 else 0.25
				c.pos.x += c.vel * burst * delta
				c.pos.y += sin(t * 16.0 + c.ph) * 38.0 * delta
			"tourist":
				c.pos.x += c.vel * delta
				if c.hit_t > 1.0:
					c.hp = c.max_hp  # clicks must be quick
			"butterfly":
				c.pos.x += c.vel * delta
				c.pos.y = c.base_y + sin(t * 2.2 + c.ph) * 55.0
	critters = critters.filter(func(c): return c.pos.x > -130.0 and c.pos.x < size.x + 130.0)
	for b in bits:
		b.age += delta
		b.pos += b.vel * delta
		b.vel.y += 260.0 * delta
	bits = bits.filter(func(b): return b.age < b.life)


func _unhandled_input(event: InputEvent) -> void:
	if not active or not (event is InputEventMouseButton):
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m: Vector2 = make_input_local(event).position
		for i in range(critters.size() - 1, -1, -1):
			var c: Dictionary = critters[i]
			var r := 48.0
			if c.type == "tourist":
				r = 80.0
			elif c.type == "butterfly":
				r = 36.0
			var hit_pos: Vector2 = c.pos + (Vector2(0, 20) if c.type == "tourist" else Vector2.ZERO)
			if hit_pos.distance_to(m) > r:
				continue
			c.hp -= 1
			c.hit_t = 0.0
			if c.hp <= 0:
				if c.type == "pigeon":
					_burst(c.pos, "feather", 12)
					sfx.emit("pop")
				elif c.type == "tourist":
					_burst(c.pos, "puff", 10)
					sfx.emit("pop")
				else:  # scared the butterfly away
					_burst(c.pos, "spark", 10)
					sfx.emit("buzz")
				critters.remove_at(i)
			else:
				_burst(c.pos, "puff", 4)
				sfx.emit("pop")
			break


func evaluate() -> int:
	bonus_time = 0.0
	bonus_text = ""
	score_bonus = 0
	_why = ""
	var n := 0
	var fly := false
	for c in critters:
		if c.pos.x < -20.0 or c.pos.x > size.x + 20.0:
			continue
		if c.type == "butterfly":
			fly = true
		elif c.type == "tourist":
			n += 2
			_why = "tourist"
		else:
			n += 1
	var q := 2 if n == 0 else (1 if n == 1 else 0)
	if patience <= 0.0 and q == 2:
		q = 1
		_why = "grumpy"
	if patience < GRUMPY_AT:
		score_bonus -= 30
	if fly:
		bonus_time = BUTTERFLY_TIME
		bonus_text = "LUCKY BUTTERFLY!"
		score_bonus += 100
	return q


func label_for(q: int) -> String:
	if _why == "tourist" and q == 0:
		return "Tourist in frame!"
	if _why == "grumpy":
		return "Grumpy faces."
	if bonus_text != "" and q > 0:
		return "Lucky butterfly!"
	return ["Photobombed!", "Wing in shot.", "Clean frame!"][q]


func _draw() -> void:
	draw_backdrop()
	var grumpy := patience < GRUMPY_AT
	var base := Vector2(0, size.y * 0.58)
	draw_person(base + Vector2(size.x * 0.42, 0), 1.7, Color(0.42, 0.64, 0.96), 1.0, 0, 1 if grumpy else 0, 0.0, "dolores")   # Dolores: blue dress, sun hat, umbrella
	draw_person(base + Vector2(size.x * 0.62, 0), 1.7, Color(0.38, 0.78, 0.68), 1.0, 0, 1 if grumpy else 0, 0.0, "jogger")   # her jogging friend
	for c in critters:
		match c.type:
			"pigeon":
				_draw_pigeon(c.pos, signf(c.vel))
			"tourist":
				_draw_tourist(c)
			_:
				_draw_butterfly(c)
	for b in bits:
		var k: float = b.age / b.life
		match b.kind:
			"feather":
				var d := Vector2.from_angle(b.rot + b.age * 6.0) * 9.0
				draw_line(b.pos - d, b.pos + d, Color(0.85, 0.87, 0.92, 1.0 - k), 3.0)
			"spark":
				draw_circle(b.pos, 4.0 * (1.0 - k), Color(1, 0.85, 0.2, 1.0 - k))
			_:
				draw_circle(b.pos, 10.0 + 22.0 * k, Color(1, 1, 1, 0.5 * (1.0 - k)))
	if photo_mode:
		return
	# patience bar
	var bar := Rect2(size.x * 0.5 - 120.0, 18.0, 240.0, 14.0)
	draw_rect(Rect2(bar.position - Vector2(3, 3), bar.size + Vector2(6, 6)), Color(0, 0, 0, 0.45))
	var col := Color(0.3, 0.85, 0.35).lerp(Color(0.9, 0.2, 0.15), 1.0 - clampf(patience / 0.6, 0.0, 1.0))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * patience, bar.size.y)), col)
	draw_string(ThemeDB.fallback_font, bar.position + Vector2(0, 32), "SUBJECT PATIENCE" if not grumpy else "GRUMPY!",
		HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 16, Color(1, 1, 1, 0.9) if not grumpy else Color(1, 0.4, 0.3))


func _draw_pigeon(c: Vector2, dir: float) -> void:
	var flap := sin(t * 22.0 + c.x * 0.05) * 6.0
	draw_circle(c, 28.0, Color(0.55, 0.57, 0.62))
	draw_circle(c + Vector2(dir * 8.0, 4.0 + flap), 17.0, Color(0.4, 0.42, 0.48))
	draw_circle(c + Vector2(dir * 24.0, -16.0), 13.0, Color(0.5, 0.52, 0.58))
	draw_circle(c + Vector2(dir * 27.0, -19.0), 2.5, Color(0.95, 0.6, 0.1))
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(dir * 35.0, -17.0), c + Vector2(dir * 46.0, -13.0), c + Vector2(dir * 35.0, -10.0)
	]), Color(0.9, 0.7, 0.2))


func _draw_tourist(c: Dictionary) -> void:
	var shake: float = 6.0 * sin(t * 50.0) if c.hit_t < 0.15 else 0.0
	var p: Vector2 = c.pos + Vector2(shake, 0)
	draw_person(p, 1.5, Color(0.36, 0.76, 0.86), 1.0, 0, 0, 0.0, "hawaii")   # the tourist: floral Hawaiian shirt
	# straw hat and a big camera
	draw_rect(Rect2(p + Vector2(-52, -52), Vector2(104, 8)), Color(0.9, 0.78, 0.4))
	draw_rect(Rect2(p + Vector2(-30, -76), Vector2(60, 26)), Color(0.9, 0.78, 0.4))
	draw_rect(Rect2(p + Vector2(-26, 8), Vector2(52, 30)), Color(0.12, 0.12, 0.15))
	draw_circle(p + Vector2(0, 23), 11.0, Color(0.55, 0.75, 0.95))
	if photo_mode:
		return
	# remaining clicks (a game hint, not part of the scene)
	for i in c.hp:
		draw_circle(p + Vector2(-14 + i * 14, -92), 5.0, Color(1, 0.3, 0.3))


func _draw_butterfly(c: Dictionary) -> void:
	var p: Vector2 = c.pos
	var w := 0.25 + 0.75 * absf(sin(t * 14.0))
	var gold := Color(1.0, 0.82, 0.15)
	draw_circle(p, 34.0, Color(1, 0.9, 0.3, 0.15))
	for s in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(s * 30.0 * w, -26.0), p + Vector2(s * 40.0 * w, 2.0)]), gold)
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(s * 34.0 * w, 4.0), p + Vector2(s * 20.0 * w, 24.0)]), Color(1.0, 0.7, 0.1))
	draw_line(p + Vector2(0, -10), p + Vector2(0, 14), Color(0.3, 0.2, 0.05), 3.0)
