extends Node2D
## Top-down walkable map built on assets/map.png (a floating island).
## The art is the background. This script adds: a CharacterBody2D player (map_player.gd), a Camera2D
## clamped to the image, StaticBody2D walls (island edge baked into map_collision.gd + the lists below),
## five photo spots you can visit in any order, and the STUDIO delivery point that unlocks at 5/5 photos.
##
## ALL COORDINATES ARE IN MAP-IMAGE PIXELS (map.png is 1448 x 1086). Tweak them right here.

const MAP_ART := "res://assets/map.png"
const MapCollision := preload("res://scripts/map_collision.gd")
const PlayerScript := preload("res://scripts/map_player.gd")

# ------------------------------------------------------------------ places (tweak me)
const HOME_POS := Vector2(1075, 792)      # spawn: front path of the HOME house (bottom-right)
const STUDIO_POS := Vector2(580, 884)     # final delivery point (bottom-left), unlocks at 5/5 photos
const ALLEY_POS := Vector2(238, 668)
const WEDDING_POS := Vector2(435, 408)
const PARK_POS := Vector2(880, 314)
const BAR_POS := Vector2(1190, 492)
const PARTY_POS := Vector2(775, 664)

const INTERACT_DIST := 85.0

# ------------------------------------------------------------------ obstacles (tweak me)
## Buildings, benches and fences the player cannot walk through.
const BLOCK_RECTS := [
	Rect2(335, 150, 190, 190),   # wedding chapel
	Rect2(140, 440, 185, 195),   # alley houses
	Rect2(1075, 245, 215, 195),  # bar
	Rect2(605, 440, 340, 165),   # party tent + balloons
	Rect2(990, 605, 240, 140),   # home
	Rect2(445, 712, 265, 128),   # studio
	Rect2(700, 225, 60, 45),     # park benches
	Rect2(790, 198, 50, 30),
	Rect2(910, 198, 50, 30),
	Rect2(990, 225, 60, 45),
	Rect2(942, 738, 92, 44),     # home fences
	Rect2(1118, 758, 75, 40),
]
## Round obstacles: [center, radius].
const BLOCK_CIRCLES := [
	[Vector2(878, 240), 66.0],   # fountain
	[Vector2(770, 215), 10.0],   # park lamps
	[Vector2(972, 215), 10.0],
]
## Tree canopy centers; only the trunk (just below the center) blocks.
const TREES := [
	Vector2(232, 305), Vector2(650, 248), Vector2(718, 168), Vector2(1038, 138),
	Vector2(1300, 455), Vector2(960, 423), Vector2(568, 447), Vector2(458, 485),
	Vector2(355, 522), Vector2(1252, 583), Vector2(830, 705), Vector2(360, 775),
]
const TREE_TRUNK_OFFSET := Vector2(0, 26)
const TREE_TRUNK_RADIUS := 15.0

## Sky dusk: the purple sky around the island darkens toward night as the clock runs out; the island
## itself only dims a little, so the walkable map stays readable. 0 = daytime, 1 = midnight.
const DUSK_SHADER := "
shader_type canvas_item;
uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform vec3 night_sky = vec3(0.05, 0.04, 0.2);
uniform float sky_strength = 0.82;
uniform float island_strength = 0.3;
// day-sky gradient (top -> middle -> bottom); edit these to restyle the sky
uniform vec3 sky_top = vec3(0.52, 0.5, 0.9);
uniform vec3 sky_mid = vec3(0.78, 0.6, 0.9);
uniform vec3 sky_bottom = vec3(1.0, 0.74, 0.8);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	// the sky is the purple backdrop: blue clearly above green (the island is green/brown/cream)
	float sky = smoothstep(0.04, 0.12, c.b - c.g);
	// replace the flat purple with a gradient, keeping the island's soft shadow (as a ratio of the old flat colour)
	float g = clamp(UV.y + (UV.x - 0.5) * 0.12, 0.0, 1.0);
	vec3 grad = g < 0.5 ? mix(sky_top, sky_mid, g * 2.0) : mix(sky_mid, sky_bottom, (g - 0.5) * 2.0);
	vec3 shade = clamp(c.rgb / vec3(0.715, 0.541, 0.78), 0.0, 1.15);
	c.rgb = mix(c.rgb, grad * shade, sky);
	float amount = dusk * mix(island_strength, sky_strength, sky);
	vec3 tint = mix(vec3(1.0), night_sky * 3.2 + vec3(0.1), 0.65);
	vec3 dark = mix(c.rgb * tint, night_sky, sky * 0.5);
	COLOR = vec4(mix(c.rgb, dark, amount), c.a);
}
"
## The sky starts darkening when this many seconds are left, and is darkest at 0:00.
const DUSK_START := 75.0
const DUSK_EASE := 0.6   # how quickly the visible darkness follows the clock (per second)

const FestiveScript := preload("res://scripts/map_festive.gd")
var festive: Node2D            # New Year's lights, bunting, sparkles, fireworks (shown after a successful delivery)
var celebrating := false       # hides the spot rings / tags / player while the countdown runs

const SKY_TOP := Color(0.52, 0.5, 0.9)
const SKY_MID := Color(0.78, 0.6, 0.9)
const SKY_BOTTOM := Color(1.0, 0.74, 0.8)
const NIGHT_SKY := Color(0.05, 0.04, 0.2)
const BACKDROP_PAD := 900.0
var backdrop: Node2D
var _backdrop_dusk := -1.0

var dusk_mat: ShaderMaterial
var dusk := 0.0
var tex: Texture2D
var map_size := Vector2(1448, 1086)
var spots: Array = []          # {name, pos: Vector2, game}
var done: Array = []
var near := -1
var active := false
var delivering := false        # all 5 photos kept: the STUDIO is now the destination
var near_studio := false

var player: CharacterBody2D
var cam: Camera2D
var decor: Node2D
var markers: Node2D
var _box := StyleBoxFlat.new()


func _load_art() -> Texture2D:
	if ResourceLoader.exists(MAP_ART):
		return load(MAP_ART)
	var img := Image.load_from_file(ProjectSettings.globalize_path(MAP_ART))
	if img:
		return ImageTexture.create_from_image(img)
	push_warning("Map art not found at %s" % MAP_ART)
	return null


func setup(spot_list: Array) -> void:
	spots = spot_list.duplicate(true)
	done.resize(spots.size())
	done.fill(false)
	tex = _load_art()
	if tex:
		map_size = tex.get_size()
	_box.set_corner_radius_all(12)
	_box.bg_color = Color(1, 0.98, 1, 0.96)
	_box.shadow_color = Color(0.45, 0.3, 0.6, 0.28)
	_box.shadow_size = 5
	_box.shadow_offset = Vector2(0, 3)

	_build_collision()

	# sky that continues past the picture's edges (used when the camera zooms out for the celebration)
	backdrop = Node2D.new()
	backdrop.z_index = -5
	backdrop.draw.connect(_draw_backdrop)
	add_child(backdrop)
	decor = Node2D.new()
	decor.draw.connect(_draw_decor)
	var sh := Shader.new()
	sh.code = DUSK_SHADER
	dusk_mat = ShaderMaterial.new()
	dusk_mat.shader = sh
	decor.material = dusk_mat
	add_child(decor)
	markers = Node2D.new()
	markers.draw.connect(_draw_markers)
	add_child(markers)
	festive = FestiveScript.new()
	add_child(festive)

	player = PlayerScript.new()
	player.position = HOME_POS
	add_child(player)
	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(map_size.x)
	cam.limit_bottom = int(map_size.y)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	player.add_child(cam)
	decor.queue_redraw()
	backdrop.queue_redraw()


## Called every frame with the seconds left. Eases toward the target so a -10s retake fades in, not pops.
func set_time_left(secs: float, delta: float) -> void:
	var target := clampf(1.0 - secs / DUSK_START, 0.0, 1.0)
	if celebration_dusk >= 0.0:
		target = celebration_dusk   # the New Year's twilight, independent of the clock
	target = target * target * (3.0 - 2.0 * target)   # smoothstep: slow start, gentle finish
	dusk = move_toward(dusk, target, DUSK_EASE * delta)
	dusk_mat.set_shader_parameter("dusk", dusk)
	if absf(dusk - _backdrop_dusk) > 0.004:
		_backdrop_dusk = dusk
		backdrop.queue_redraw()


## Success screen: the map stays, but gameplay UI goes away and the festive dressing fades in.
## The sky eases to a warm twilight instead of following the (now irrelevant) clock.
func set_celebrating(on: bool) -> void:
	celebrating = on
	markers.visible = not on
	player.visible = not on
	festive.set_shown(on)
	if on:
		festive.stop_fireworks()
		celebration_dusk = 0.38                 # warm lavender twilight
		cam.position_smoothing_enabled = false
		cam.zoom = Vector2(0.66, 0.66)          # the whole island fits on screen
		cam.global_position = map_size * 0.5
	else:
		celebration_dusk = -1.0
		cam.zoom = Vector2.ONE
		cam.position = Vector2.ZERO             # back on the player
		cam.position_smoothing_enabled = true


var celebration_dusk := -1.0   # >= 0 while a fixed twilight overrides the clock-driven sky


func reset() -> void:
	set_celebrating(false)
	festive.stop_fireworks()
	dusk = 0.0
	dusk_mat.set_shader_parameter("dusk", 0.0)
	done.fill(false)
	near = -1
	near_studio = false
	delivering = false
	player.delivering = false
	player.deliver_target = STUDIO_POS
	player.position = HOME_POS
	player.velocity = Vector2.ZERO
	player.facing = Vector2.DOWN
	cam.reset_smoothing()


func set_active(on: bool) -> void:
	active = on
	player.enabled = on  # also hides the camera bubble
	if not on:
		player.velocity = Vector2.ZERO


func set_done(i: int) -> void:
	done[i] = true
	if not done.has(false):
		set_delivering(true)


func set_delivering(on: bool) -> void:
	delivering = on
	player.delivering = on
	player.deliver_target = STUDIO_POS


func nearest_spot() -> int:
	var best := -1
	var bd := INTERACT_DIST
	for i in spots.size():
		if done[i]:
			continue
		var d: float = player.position.distance_to(spots[i].pos)
		if d < bd:
			bd = d
			best = i
	return best


## True when the player is standing at the STUDIO (whether or not it is unlocked yet).
func at_studio() -> bool:
	return player.position.distance_to(STUDIO_POS) < INTERACT_DIST


func can_deliver() -> bool:
	return delivering and at_studio()


func _process(_delta: float) -> void:
	near = nearest_spot() if active else -1
	near_studio = active and at_studio()
	markers.queue_redraw()


# ------------------------------------------------------------------ collision

func _build_collision() -> void:
	var body := StaticBody2D.new()
	body.name = "Obstacles"
	add_child(body)
	# island edge (baked from the art by tools/bake_map.gd): closed wall outlines
	for outline in MapCollision.OUTLINES:
		var segs := PackedVector2Array()
		var n: int = outline.size() / 2
		for k in n:
			var a := Vector2(outline[k * 2], outline[k * 2 + 1])
			var b := Vector2(outline[((k + 1) % n) * 2], outline[((k + 1) % n) * 2 + 1])
			segs.append(a)
			segs.append(b)
		var cs := CollisionShape2D.new()
		var sh := ConcavePolygonShape2D.new()
		sh.segments = segs
		cs.shape = sh
		body.add_child(cs)
	# failsafe walls just outside the image
	for r in [
		Rect2(-300, -300, map_size.x + 600, 300),
		Rect2(-300, map_size.y, map_size.x + 600, 300),
		Rect2(-300, -300, 300, map_size.y + 600),
		Rect2(map_size.x, -300, 300, map_size.y + 600),
	]:
		_add_rect(body, r)
	for r in BLOCK_RECTS:
		_add_rect(body, r)
	for c in BLOCK_CIRCLES:
		_add_circle(body, c[0], c[1])
	for t in TREES:
		_add_circle(body, t + TREE_TRUNK_OFFSET, TREE_TRUNK_RADIUS)


func _add_circle(body: StaticBody2D, p: Vector2, r: float) -> void:
	var cs := CollisionShape2D.new()
	var sh := CircleShape2D.new()
	sh.radius = r
	cs.shape = sh
	cs.position = p
	body.add_child(cs)


func _add_rect(body: StaticBody2D, rect: Rect2) -> void:
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = rect.size
	cs.shape = sh
	cs.position = rect.position + rect.size * 0.5
	body.add_child(cs)


# ------------------------------------------------------------------ drawing

## The same sky colour the shader paints inside the picture (gradient, tilt, dusk), for any point.
func _sky_at(p: Vector2) -> Color:
	var g := clampf(p.y / map_size.y + (p.x / map_size.x - 0.5) * 0.12, 0.0, 1.0)
	var c: Color = SKY_TOP.lerp(SKY_MID, g * 2.0) if g < 0.5 else SKY_MID.lerp(SKY_BOTTOM, (g - 0.5) * 2.0)
	var night := Vector3(NIGHT_SKY.r, NIGHT_SKY.g, NIGHT_SKY.b)
	var tint := Vector3.ONE.lerp(night * 3.2 + Vector3(0.1, 0.1, 0.1), 0.65)
	var lit := Vector3(c.r * tint.x, c.g * tint.y, c.b * tint.z).lerp(night, 0.5)
	var out := Vector3(c.r, c.g, c.b).lerp(lit, dusk * 0.82)
	return Color(out.x, out.y, out.z)


func _draw_backdrop() -> void:
	var xs := [-BACKDROP_PAD, 0.0, map_size.x, map_size.x + BACKDROP_PAD]
	var ys := [-BACKDROP_PAD, 0.0, map_size.y * 0.25, map_size.y * 0.5, map_size.y * 0.75, map_size.y, map_size.y + BACKDROP_PAD]
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			var a := Vector2(xs[i], ys[j])
			var b := Vector2(xs[i + 1], ys[j])
			var c := Vector2(xs[i + 1], ys[j + 1])
			var d := Vector2(xs[i], ys[j + 1])
			backdrop.draw_polygon(PackedVector2Array([a, b, c, d]), PackedColorArray([_sky_at(a), _sky_at(b), _sky_at(c), _sky_at(d)]))


func _draw_decor() -> void:
	if tex:
		decor.draw_texture(tex, Vector2.ZERO)
	else:
		decor.draw_rect(Rect2(Vector2.ZERO, map_size), Color(0.6, 0.78, 0.4))


## Soft pastel rings and tags; no heavy outlines, to match the art.
func _draw_markers() -> void:
	var tm := Time.get_ticks_msec() / 1000.0
	var font := ThemeDB.fallback_font
	for i in spots.size():
		var p: Vector2 = spots[i].pos
		if done[i]:
			markers.draw_circle(p, 26.0, Color(0.55, 0.85, 0.6, 0.35))
			var g := Color(0.35, 0.75, 0.5, 0.95)
			markers.draw_line(p + Vector2(-11, 1), p + Vector2(-3, 9), g, 5.0)
			markers.draw_line(p + Vector2(-3, 9), p + Vector2(13, -9), g, 5.0)
			markers.draw_string(font, p + Vector2(-50, 40), "PHOTO KEPT", HORIZONTAL_ALIGNMENT_CENTER, 100, 14, Color(0.3, 0.6, 0.4, 0.9))
			continue
		var pulse := 0.5 + 0.5 * sin(tm * 3.6 + float(i))
		markers.draw_circle(p, 42.0 + 6.0 * pulse, Color(1.0, 0.72, 0.85, 0.16 + 0.12 * pulse))
		markers.draw_circle(p, 30.0, Color(1.0, 0.85, 0.5, 0.35))
		markers.draw_arc(p, 30.0, 0.0, TAU, 36, Color(1, 1, 1, 0.8), 3.0)
		_draw_star(p, 11.0 + pulse, Color(1.0, 0.95, 0.75, 0.95))
		if i == near:
			_tag(p + Vector2(0, -62.0 + sin(tm * 7.0) * 3.0), "E  Photograph", font)

	# STUDIO
	var s := STUDIO_POS
	if delivering:
		var pu := 0.5 + 0.5 * sin(tm * 5.0)
		markers.draw_circle(s, 62.0 + 9.0 * pu, Color(1.0, 0.85, 0.35, 0.18 + 0.14 * pu))
		markers.draw_circle(s, 38.0, Color(1.0, 0.8, 0.45, 0.5))
		markers.draw_arc(s, 38.0, 0.0, TAU, 40, Color(1, 1, 1, 0.9), 3.5)
		_draw_star(s, 15.0 + 2.0 * pu, Color(1, 1, 0.9, 1.0))
		for k in 5:
			var a := tm * 1.6 + k * TAU / 5.0
			_draw_star(s + Vector2.from_angle(a) * (58.0 + 4.0 * pu), 4.0, Color(1, 0.95, 0.7, 0.9))
		_tag(s + Vector2(0, -74.0 + sin(tm * 7.0) * 3.0), "E  DELIVER PHOTOS" if near_studio else "STUDIO - deliver here!", font, true)
	else:
		# locked: a quiet padlock, with a hint when the player walks up
		var lc := Color(0.62, 0.5, 0.78, 0.85)
		markers.draw_circle(s, 24.0, Color(1, 1, 1, 0.45))
		markers.draw_arc(s + Vector2(0, -6), 7.0, PI, TAU, 10, lc, 3.0)
		markers.draw_style_box(_pill(lc), Rect2(s + Vector2(-10, -7), Vector2(20, 15)))
		if near_studio:
			_tag(s + Vector2(0, -54.0), "Keep all %d photos first" % spots.size(), font)


func _pill(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(4)
	return sb


func _tag(center: Vector2, text: String, font: Font, gold: bool = false) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 26.0
	var r := Rect2(center + Vector2(-w * 0.5, -15), Vector2(w, 30))
	var sb := _box.duplicate() as StyleBoxFlat
	if gold:
		sb.bg_color = Color(1.0, 0.95, 0.8, 0.97)
	markers.draw_style_box(sb, r)
	markers.draw_string(font, r.position + Vector2(0, 21), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17,
		Color(0.55, 0.38, 0.1) if gold else Color(0.45, 0.3, 0.6))


func _draw_star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		pts.append(c + Vector2.from_angle(-PI * 0.5 + k * TAU / 10.0) * (r if k % 2 == 0 else r * 0.45))
	markers.draw_colored_polygon(pts, col)
