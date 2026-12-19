extends "res://scripts/minigame.gd"
## Reaction: click pigeons to shoo them, then snap while the frame is clear.

var pigeons: Array = []  # {pos: Vector2, vel: float}
var puffs: Array = []    # {pos: Vector2, age: float}
var spawn_timer := 0.0


func _init() -> void:
	super._init()
	title = "PHOTOBOMB DODGE"
	brief = "Pigeons everywhere. Shoo them, then snap."
	hint = "Click pigeons to shoo them  ·  Space to snap a clear frame"
	click_snaps = false


func _reset() -> void:
	pigeons.clear()
	puffs.clear()
	spawn_timer = 0.5
	_spawn(true)
	_spawn(true)


func _spawn(inside: bool = false) -> void:
	var from_left := randf() < 0.5
	var speed := randf_range(220.0, 320.0) * (1.0 if from_left else -1.0)
	var x := -60.0 if from_left else size.x + 60.0
	if inside:
		x = randf_range(size.x * 0.25, size.x * 0.75)
	pigeons.append({"pos": Vector2(x, randf_range(90.0, size.y - 170.0)), "vel": speed})


func _tick(delta: float) -> void:
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = randf_range(0.6, 1.2)
		_spawn()
	for p in pigeons:
		p.pos.x += p.vel * delta
	pigeons = pigeons.filter(func(p): return p.pos.x > -100.0 and p.pos.x < size.x + 100.0)
	for f in puffs:
		f.age += delta
	puffs = puffs.filter(func(f): return f.age < 0.35)


func _unhandled_input(event: InputEvent) -> void:
	if not active or not (event is InputEventMouseButton):
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m := get_local_mouse_position()
		for i in range(pigeons.size() - 1, -1, -1):
			if pigeons[i].pos.distance_to(m) < 48.0:
				puffs.append({"pos": pigeons[i].pos, "age": 0.0})
				pigeons.remove_at(i)
				break


func evaluate() -> int:
	var n := 0
	for p in pigeons:
		if p.pos.x > -20.0 and p.pos.x < size.x + 20.0:
			n += 1
	if n == 0:
		return 2
	if n == 1:
		return 1
	return 0


func label_for(q: int) -> String:
	return ["Photobombed!", "Wing in shot.", "Clean frame!"][q]


func _draw() -> void:
	draw_backdrop()
	var base := Vector2(0, size.y * 0.58)
	draw_person(base + Vector2(size.x * 0.42, 0), 1.7, Color(0.7, 0.2, 0.3))
	draw_person(base + Vector2(size.x * 0.58, 0), 1.7, Color(0.2, 0.5, 0.35))
	for p in pigeons:
		_draw_pigeon(p.pos, signf(p.vel))
	for f in puffs:
		var k: float = f.age / 0.35
		draw_circle(f.pos, 20.0 + 40.0 * k, Color(1, 1, 1, 0.6 * (1.0 - k)))


func _draw_pigeon(c: Vector2, dir: float) -> void:
	draw_circle(c, 28.0, Color(0.55, 0.57, 0.62))
	draw_circle(c + Vector2(dir * 8.0, 4.0), 17.0, Color(0.4, 0.42, 0.48))
	draw_circle(c + Vector2(dir * 24.0, -16.0), 13.0, Color(0.5, 0.52, 0.58))
	draw_circle(c + Vector2(dir * 27.0, -19.0), 2.5, Color(0.95, 0.6, 0.1))
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(dir * 35.0, -17.0), c + Vector2(dir * 46.0, -13.0), c + Vector2(dir * 35.0, -10.0)
	]), Color(0.9, 0.7, 0.2))
