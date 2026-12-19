extends Node2D
## New Year's dressing for the map, drawn in map-image pixels so it sits ON the island and follows the camera:
## string lights, bunting, twinkling sparkles, drifting confetti and pastel fireworks.
## Everything is custom-drawn (anti-aliased) and fades in/out through `amount`. No dark shapes anywhere.

const MAP_W := 1448.0
const MAP_H := 1086.0
const PASTELS := [
	Color(1.0, 0.72, 0.82), Color(1.0, 0.88, 0.62), Color(0.72, 0.85, 1.0),
	Color(0.78, 0.95, 0.82), Color(0.86, 0.76, 1.0), Color(1.0, 0.8, 0.7),
]

var amount := 0.0              # 0 = invisible, 1 = fully dressed
var shown := false
var sparkles: Array = []       # {pos, phase, size, col}
var confetti: Array = []       # {pos, vel, rot, spin, col, size}
var rockets: Array = []        # {pos, vel, burst_y, col}
var bursts: Array = []         # {pos, col, age, sparks: [{ang, speed, size}]}
var strings: Array = []        # [PackedVector2Array] each a drooping line of lights
var flags: Array = []          # bunting lines: {points: PackedVector2Array}
var fireworks_on := false
var next_rocket := 0.0
var on_boom := Callable()      # main.gd hooks a soft pop sound here
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20261231
	z_index = 5
	for i in 70:
		sparkles.append({"pos": Vector2(_rng.randf_range(0, MAP_W), _rng.randf_range(0, MAP_H)),
			"phase": _rng.randf() * TAU, "size": _rng.randf_range(4.0, 11.0), "col": PASTELS[_rng.randi() % PASTELS.size()]})
	for i in 46:
		confetti.append(_new_confetti(true))
	# light strings and bunting follow the soft arcs between landmarks
	for pair in [
		[Vector2(160, 640), Vector2(720, 430), 70.0],      # alley -> party tent
		[Vector2(720, 430), Vector2(1190, 300), 60.0],     # party tent -> bar
		[Vector2(420, 225), Vector2(980, 215), 90.0],      # wedding -> park
		[Vector2(120, 660), Vector2(520, 880), 60.0],      # island edge near the studio
	]:
		strings.append(_droop(pair[0], pair[1], pair[2], 14))
	for pair in [
		[Vector2(700, 150), Vector2(1150, 190), 46.0],
		[Vector2(1000, 560), Vector2(1250, 700), 40.0],
		[Vector2(380, 760), Vector2(740, 820), 44.0],
	]:
		flags.append({"points": _droop(pair[0], pair[1], pair[2], 9)})


func _droop(a: Vector2, b: Vector2, sag: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n + 1:
		var u := float(k) / float(n)
		pts.append(a.lerp(b, u) + Vector2(0, sin(u * PI) * sag))
	return pts


func _new_confetti(anywhere: bool) -> Dictionary:
	return {"pos": Vector2(_rng.randf_range(0, MAP_W), _rng.randf_range(0, MAP_H) if anywhere else -20.0),
		"vel": Vector2(_rng.randf_range(-12, 12), _rng.randf_range(14, 34)), "rot": _rng.randf() * TAU,
		"spin": _rng.randf_range(-2.0, 2.0), "col": PASTELS[_rng.randi() % PASTELS.size()], "size": _rng.randf_range(4.0, 8.0)}


func set_shown(on: bool) -> void:
	shown = on
	if not on:
		fireworks_on = false


func start_fireworks() -> void:
	fireworks_on = true
	next_rocket = 0.0
	# an opening salvo so the sky is never empty
	for i in 3:
		_launch(i * 0.0)


func stop_fireworks() -> void:
	fireworks_on = false
	rockets.clear()
	bursts.clear()


func _launch(_d: float) -> void:
	var x := _rng.randf_range(160.0, MAP_W - 160.0)
	rockets.append({"pos": Vector2(x, MAP_H * 0.62), "vel": Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-430, -350)),
		"burst_y": _rng.randf_range(90.0, 360.0), "col": PASTELS[_rng.randi() % PASTELS.size()]})


func _burst(pos: Vector2, col: Color) -> void:
	var sp: Array = []
	var n := _rng.randi_range(34, 50)
	var ring := _rng.randf() < 0.5
	for i in n:
		sp.append({"ang": TAU * float(i) / float(n) + _rng.randf() * 0.1,
			"speed": (150.0 if ring else _rng.randf_range(60.0, 190.0)) * _rng.randf_range(0.92, 1.08), "size": _rng.randf_range(2.5, 4.5)})
	bursts.append({"pos": pos, "col": col, "age": 0.0, "sparks": sp, "col2": PASTELS[_rng.randi() % PASTELS.size()]})
	if on_boom.is_valid():
		on_boom.call()


func _process(delta: float) -> void:
	_t += delta
	amount = move_toward(amount, 1.0 if shown else 0.0, delta / 1.2)
	visible = amount > 0.001 or bursts.size() > 0 or rockets.size() > 0
	if not visible:
		return
	for c in confetti:
		c.pos += c.vel * delta
		c.rot += c.spin * delta
		if c.pos.y > MAP_H + 10.0:
			var n := _new_confetti(false)
			c.pos = n.pos
	if fireworks_on:
		next_rocket -= delta
		if next_rocket <= 0.0:
			next_rocket = _rng.randf_range(0.35, 0.8)
			_launch(0.0)
	for r in rockets:
		r.pos += r.vel * delta
		r.vel.y += 120.0 * delta
	var still: Array = []
	for r in rockets:
		if r.pos.y <= r.burst_y or r.vel.y >= 0.0:
			_burst(r.pos, r.col)
		else:
			still.append(r)
	rockets = still
	for b in bursts:
		b.age += delta
	bursts = bursts.filter(func(b): return b.age < 1.9)
	queue_redraw()


func _draw() -> void:
	var a := amount
	if a > 0.001:
		_draw_tint(a)
		for s in strings:
			_draw_lights(s, a)
		for f in flags:
			_draw_bunting(f.points, a)
		for c in confetti:
			var cc: Color = c.col
			draw_set_transform(c.pos, c.rot, Vector2.ONE)
			draw_rect(Rect2(-c.size, -c.size * 0.5, c.size * 2.0, c.size), Color(cc.r, cc.g, cc.b, 0.8 * a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for sp in sparkles:
			var tw := 0.5 + 0.5 * sin(_t * 2.4 + sp.phase)
			_star(sp.pos, sp.size * (0.55 + 0.45 * tw), Color(sp.col.r, sp.col.g, sp.col.b, (0.25 + 0.65 * tw) * a))
	for r in rockets:
		var rc: Color = r.col
		draw_circle(r.pos, 3.5, Color(1, 1, 0.95, 0.95))
		for k in 5:
			draw_circle(r.pos - r.vel.normalized() * (7.0 + k * 7.0), 3.0 - k * 0.45, Color(rc.r, rc.g, rc.b, 0.55 - k * 0.1))
	for b in bursts:
		var life: float = b.age / 1.9
		var fade := 1.0 - life * life
		for s in b.sparks:
			var d: Vector2 = Vector2.from_angle(s.ang) * s.speed * (1.0 - pow(1.0 - minf(b.age, 1.4) / 1.4, 2.0)) * 1.05
			var p: Vector2 = b.pos + d + Vector2(0, 50.0 * b.age * b.age)
			var col: Color = b.col if int(s.ang * 7.0) % 2 == 0 else b.col2
			draw_circle(p, s.size * (1.0 - life * 0.6) + 2.5, Color(col.r, col.g, col.b, 0.22 * fade))
			draw_circle(p, s.size * (1.0 - life * 0.6), Color(col.r, col.g, col.b, 0.95 * fade))
			draw_circle(p, s.size * 0.4, Color(1, 1, 1, 0.9 * fade))


## Warm twilight wash: a lavender-to-peach veil over the whole map (no dark slabs).
func _draw_tint(a: float) -> void:
	var top := Color(0.62, 0.55, 0.92, 0.22 * a)
	var bot := Color(1.0, 0.78, 0.7, 0.2 * a)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(MAP_W, 0), Vector2(MAP_W, MAP_H), Vector2(0, MAP_H)]),
		PackedColorArray([top, top, bot, bot]))


func _draw_lights(pts: PackedVector2Array, a: float) -> void:
	draw_polyline(pts, Color(0.98, 0.9, 0.82, 0.7 * a), 2.0, true)
	for k in pts.size():
		var tw := 0.5 + 0.5 * sin(_t * 3.0 + k * 1.7)
		var col: Color = PASTELS[k % PASTELS.size()]
		draw_circle(pts[k], 11.0 + 3.0 * tw, Color(col.r, col.g, col.b, 0.18 * a))
		draw_circle(pts[k], 5.0, Color(col.r, col.g, col.b, (0.7 + 0.3 * tw) * a))
		draw_circle(pts[k] + Vector2(-1.2, -1.4), 1.8, Color(1, 1, 1, 0.9 * a))


func _draw_bunting(pts: PackedVector2Array, a: float) -> void:
	draw_polyline(pts, Color(1.0, 0.95, 0.9, 0.85 * a), 2.0, true)
	for k in pts.size() - 1:
		var m := (pts[k] + pts[k + 1]) * 0.5
		var col: Color = PASTELS[(k + 2) % PASTELS.size()]
		var sway := sin(_t * 1.6 + k) * 2.5
		draw_colored_polygon(PackedVector2Array([m + Vector2(-13, 0), m + Vector2(13, 0), m + Vector2(sway, 26)]), Color(col.r, col.g, col.b, 0.95 * a))
		draw_circle(m + Vector2(sway * 0.4, 9), 2.5, Color(1, 1, 1, 0.55 * a))


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 8:
		pts.append(c + Vector2.from_angle(-PI * 0.5 + k * TAU / 8.0) * (r if k % 2 == 0 else r * 0.28))
	draw_colored_polygon(pts, col)
