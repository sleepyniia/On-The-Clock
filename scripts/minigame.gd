extends Control
## Base class for all viewfinder minigames.
## Subclasses override _reset(), _tick(), evaluate() and label_for().
## evaluate() must also fill bonus_time / bonus_text / score_bonus for the snap.

signal sfx(name: String)  ## Sound hook, main.gd plays it.
signal snap_requested     ## Only used when custom_snap is true.

var title := ""
var brief := ""
var hint := ""
## If true, a Left-Click also takes the photo (in addition to Space).
var click_snaps := true
## If true, main.gd ignores Space/Click and waits for the minigame to emit snap_requested
## (used by hold-and-release minigames).
var custom_snap := false
var active := false
var t := 0.0

## Filled in by evaluate(): applied by main.gd if the player KEEPS the shot.
var bonus_time := 0.0
var bonus_text := ""
var score_bonus := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func start() -> void:
	t = 0.0
	bonus_time = 0.0
	bonus_text = ""
	score_bonus = 0
	photo_mode = false
	_reset()
	active = true
	queue_redraw()


## True only for the single frame the photo is captured. _draw() must skip every HUD element
## (meters, bars, cue cards, labels, tells) when this is set, so the Polaroid is a clean picture.
var photo_mode := false


func set_photo_mode(on: bool) -> void:
	photo_mode = on
	queue_redraw()


## Called once when the player starts a NEW photo spot (not on a retake).
func begin_spot() -> void:
	pass


func freeze() -> void:
	active = false
	queue_redraw()


func _process(delta: float) -> void:
	if active:
		t += delta
		_tick(delta)
		queue_redraw()


func _reset() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


## 0 = bad, 1 = okay, 2 = perfect. Called at the moment of the snap.
func evaluate() -> int:
	return 0


func label_for(q: int) -> String:
	return ["Bad.", "Okay.", "Perfect!"][q]


# ---------- scene background (art from assets/*_background.png) ----------

var bg_tex: Texture2D
var bg_insets := Vector4.ZERO   # pixels trimmed off the source image: left, top, right, bottom
var bg_focus := 0.6             # 0 = keep the top of the picture, 1 = keep the bottom, when it must be cropped


## Loads the art and trims baked-in edge strips. Falls back to the old drawn backdrop if the file is missing.
func set_background(path: String, insets: Vector4, focus: float = 0.6) -> void:
	bg_insets = insets
	bg_focus = focus
	if ResourceLoader.exists(path):
		bg_tex = load(path)
	else:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img:
			bg_tex = ImageTexture.create_from_image(img)
		else:
			push_warning("Background not found: " + path)


## Source rectangle (after trimming) that is visible, scaled to cover the whole area (no margins).
func _bg_view() -> Dictionary:
	var ts := bg_tex.get_size()
	var src := Rect2(bg_insets.x, bg_insets.y, ts.x - bg_insets.x - bg_insets.z, ts.y - bg_insets.y - bg_insets.w)
	var sc := maxf(size.x / src.size.x, size.y / src.size.y)
	var vis := size / sc
	var off := (src.size - vis) * Vector2(0.5, bg_focus)
	return {"scale": sc, "rect": Rect2(src.position + off, vis)}


## Where a point of the source picture lands inside this control.
func bg_point(p: Vector2) -> Vector2:
	var v := _bg_view()
	return (p - v.rect.position) * v.scale


func draw_backdrop() -> void:
	if bg_tex:
		var v := _bg_view()
		draw_texture_rect_region(bg_tex, Rect2(Vector2.ZERO, size), v.rect)
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.55, 0.76, 0.92))
	# distant buildings
	var base := size.y * 0.72
	for i in 9:
		var w := 90.0 + float((i * 37) % 50)
		var h := 120.0 + float((i * 71) % 130)
		var shade := 0.52 + 0.04 * float(i % 3)
		draw_rect(Rect2(i * 115.0 - 20.0, base - h, w, h), Color(shade, shade + 0.05, shade + 0.12))
	draw_rect(Rect2(0, base, size.x, size.y - base), Color(0.42, 0.6, 0.38))
	draw_string(ThemeDB.fallback_font, Vector2(size.x - 150.0, 56.0), "2026",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 1, 1, 0.55))


## eyes: 0 open, 1 closed, 2 squint (about to blink), 3 open and looking up.
## mouth: 0 smile, 1 frown, 2 big grin.  dip: head offset in px (before scale).
func draw_person(c: Vector2, s: float, col: Color, alpha: float = 1.0, eyes: int = 0, mouth: int = 0, dip: float = 0.0) -> void:
	draw_rect(Rect2(c + Vector2(-34, 20) * s, Vector2(68, 90) * s), Color(col.r, col.g, col.b, alpha))
	var hc := c + Vector2(0, dip) * s
	draw_circle(hc + Vector2(0, -8) * s, 30.0 * s, Color(0.93, 0.76, 0.62, alpha))
	var ink := Color(0.1, 0.1, 0.12, alpha)
	var ey := hc + Vector2(0, -14) * s
	for dx in [-11.0, 11.0]:
		var ep: Vector2 = ey + Vector2(dx, 0) * s
		match eyes:
			1:
				draw_line(ep - Vector2(5, 0) * s, ep + Vector2(5, 0) * s, ink, 3.0 * s)
			2:
				draw_line(ep - Vector2(6, 0) * s, ep + Vector2(6, 0) * s, ink, 5.5 * s)
			3:
				draw_circle(ep, 6.5 * s, Color(1, 1, 1, alpha))
				draw_circle(ep + Vector2(0, -2.8) * s, 3.4 * s, ink)
			_:
				draw_circle(ep, 4.5 * s, ink)
	var mc := hc + Vector2(0, 2) * s
	match mouth:
		1:
			draw_arc(mc + Vector2(0, 16) * s, 12.0 * s, PI + 0.4, TAU - 0.4, 10, ink, 2.5 * s)
		2:
			draw_colored_polygon(PackedVector2Array([
				mc + Vector2(-15, 4) * s, mc + Vector2(15, 4) * s, mc + Vector2(10, 20) * s, mc + Vector2(-10, 20) * s
			]), ink)
		_:
			draw_arc(mc, 12.0 * s, 0.3, PI - 0.3, 10, ink, 2.5 * s)
