extends Control
## Base class for all viewfinder minigames.
## Subclasses override _reset(), _tick(), evaluate() and label_for().
## evaluate() must also fill bonus_time / bonus_text / score_bonus for the snap.

signal sfx(name: String)  ## Sound hook, main.gd plays it.
signal snap_requested     ## Only used when custom_snap is true.

var title := ""
var brief := ""
var hint := ""
## Short tips shown on the sticky note of the pre-shot card (one bullet each).
var tips: Array = []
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
## outfit: "" (plain), "hoodie", "dolores", "bartender", "stacy", "tux", "stripes", "disco", "jogger", "hawaii".
func draw_person(c: Vector2, s: float, col: Color, alpha: float = 1.0, eyes: int = 0, mouth: int = 0, dip: float = 0.0, outfit: String = "") -> void:
	var hc := c + Vector2(0, dip) * s
	if outfit != "":
		_outfit_back(outfit, hc, s, alpha, col)   # hair / hood behind the head
	draw_rect(Rect2(c + Vector2(-34, 20) * s, Vector2(68, 90) * s), Color(col.r, col.g, col.b, alpha))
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
	if outfit != "":
		_outfit_front(outfit, c, hc, s, alpha, col)   # clothes, hats and props over the body and head


# ---------- outfits ----------

const SKIN := Color(0.93, 0.76, 0.62)


func _c(col: Color, a: float) -> Color:
	return Color(col.r, col.g, col.b, col.a * a)


func _p(o: Vector2, s: float, x: float, y: float) -> Vector2:
	return o + Vector2(x, y) * s


func _ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 22:
		var an := TAU * float(k) / 22.0
		pts.append(center + Vector2(cos(an) * rx, sin(an) * ry))
	draw_colored_polygon(pts, col)


func _poly(o: Vector2, s: float, pts: Array, col: Color) -> void:
	var out := PackedVector2Array()
	for q in pts:
		out.append(_p(o, s, q[0], q[1]))
	draw_colored_polygon(out, col)


func _outfit_back(outfit: String, hc: Vector2, s: float, a: float, col: Color) -> void:
	match outfit:
		"hoodie":   # hood up around the head, bunched at the neck
			var hood := _c(col.darkened(0.14), a)
			draw_circle(_p(hc, s, 0, 24), 25.0 * s, hood)
			draw_arc(_p(hc, s, 0, -6), 35.0 * s, PI * 0.93, PI * 2.07, 24, hood, 15.0 * s)
		"dolores":   # long brown hair
			var hair := _c(Color(0.42, 0.26, 0.2), a)
			draw_circle(_p(hc, s, 0, -6), 34.0 * s, hair)
			draw_rect(Rect2(_p(hc, s, -34, -6), Vector2(68, 62) * s), hair)
		"stacy":   # big pink hair with two buns
			var hair := _c(Color(0.96, 0.5, 0.74), a)
			draw_circle(_p(hc, s, -25, -32), 14.0 * s, hair)
			draw_circle(_p(hc, s, 25, -32), 14.0 * s, hair)
			draw_circle(_p(hc, s, 0, -6), 35.0 * s, hair)
			draw_rect(Rect2(_p(hc, s, -35, -6), Vector2(70, 40) * s), hair)
		"jogger":   # high ponytail
			var hair := _c(Color(0.35, 0.22, 0.14), a)
			draw_circle(_p(hc, s, -36, -16), 13.0 * s, hair)
			draw_circle(_p(hc, s, -45, 0), 10.0 * s, hair)
			draw_circle(_p(hc, s, 0, -8), 32.0 * s, hair)
		"disco":   # afro
			draw_circle(_p(hc, s, 0, -14), 47.0 * s, _c(Color(0.28, 0.16, 0.1), a))


func _outfit_front(outfit: String, c: Vector2, hc: Vector2, s: float, a: float, col: Color) -> void:
	var white := _c(Color(0.99, 0.98, 0.98), a)
	var gold := _c(Color(1.0, 0.82, 0.32), a)
	match outfit:
		"hoodie":
			var dk := _c(col.darkened(0.22), a)
			var lt := _c(col.lightened(0.2), a)
			_poly(c, s, [[-22, 74], [22, 74], [29, 101], [-29, 101]], dk)               # kangaroo pocket
			draw_line(_p(c, s, -22, 74), _p(c, s, 22, 74), lt, 2.0 * s)
			_poly(c, s, [[-13, 21], [13, 21], [0, 40]], _c(SKIN, a))                     # neckline
			draw_line(_p(c, s, -13, 21), _p(c, s, 0, 40), lt, 4.0 * s)
			draw_line(_p(c, s, 13, 21), _p(c, s, 0, 40), lt, 4.0 * s)
			for sx in [-1.0, 1.0]:                                                      # drawstrings
				draw_line(_p(c, s, 6.0 * sx, 34), _p(c, s, 9.0 * sx, 62), white, 2.0 * s)
				draw_circle(_p(c, s, 9.0 * sx, 63), 2.6 * s, white)
			draw_rect(Rect2(_p(c, s, -34, 102), Vector2(68, 8) * s), dk)                 # hem band
		"dolores":
			var blue := _c(col, a)
			_poly(c, s, [[-34, 62], [34, 62], [60, 114], [-60, 114]], blue)             # flared skirt
			draw_rect(Rect2(_p(c, s, -34, 56), Vector2(68, 7) * s), white)               # belt
			_ellipse(_p(c, s, -10, 26), 9.0 * s, 6.0 * s, white)                         # collar
			_ellipse(_p(c, s, 10, 26), 9.0 * s, 6.0 * s, white)
			for d in [[-22, 40], [0, 44], [22, 38], [-38, 82], [-14, 90], [14, 80], [38, 92], [-4, 104], [28, 108], [-30, 106]]:
				draw_circle(_p(c, s, d[0], d[1]), 3.0 * s, _c(Color(1, 1, 1, 0.85), a))   # polka dots
			# sun hat: wide brim, crown, ribbon with a bow
			var straw := _c(Color(0.97, 0.87, 0.58), a)
			_ellipse(_p(hc, s, 0, -32), 57.0 * s, 12.0 * s, straw)
			_ellipse(_p(hc, s, 0, -44), 27.0 * s, 21.0 * s, straw)
			draw_rect(Rect2(_p(hc, s, -27, -38), Vector2(54, 8) * s), _c(Color(0.45, 0.65, 0.95), a))
			_poly(hc, s, [[20, -34], [34, -42], [34, -26]], _c(Color(0.45, 0.65, 0.95), a))
			_poly(hc, s, [[20, -34], [8, -42], [8, -26]], _c(Color(0.45, 0.65, 0.95), a))
			# umbrella held out to the right
			var pink := _c(Color(1.0, 0.8, 0.88), a)
			var top := _p(c, s, 52, -50)
			draw_line(_p(c, s, 34, 38), _p(c, s, 52, 58), blue, 9.0 * s)                  # arm
			draw_line(_p(c, s, 52, 60), top, _c(Color(0.5, 0.38, 0.32), a), 3.0 * s)      # handle
			var rim := PackedVector2Array()
			for k in 25:
				var an := PI + PI * float(k) / 24.0
				rim.append(top + Vector2(cos(an) * 66.0, sin(an) * 42.0) * s)
			draw_colored_polygon(rim, pink)
			for k in 6:                                                                  # white panels
				var a0 := PI + PI * float(k) / 6.0
				var a1 := PI + PI * float(k + 1) / 6.0
				if k % 2 == 0:
					draw_colored_polygon(PackedVector2Array([top, top + Vector2(cos(a0), sin(a0)) * Vector2(66, 42) * s, top + Vector2(cos(a1), sin(a1)) * Vector2(66, 42) * s]), _c(Color(1, 1, 1, 0.85), a))
			for k in 4:                                                                  # scalloped edge
				draw_circle(top + Vector2(-49.5 + k * 33.0, 0) * s, 16.5 * s, pink)
			draw_circle(top + Vector2(0, -42) * s, 3.4 * s, _c(Color(0.5, 0.38, 0.32), a))
			draw_circle(_p(c, s, 52, 60), 7.0 * s, _c(SKIN, a))
		"bartender":
			var black := _c(Color(0.11, 0.11, 0.15), a)
			_poly(c, s, [[-34, 20], [-9, 20], [0, 64], [0, 110], [-34, 110]], black)     # waistcoat
			_poly(c, s, [[34, 20], [9, 20], [0, 64], [0, 110], [34, 110]], black)
			for by in [74.0, 88.0, 102.0]:
				draw_circle(_p(c, s, 0, by), 2.4 * s, gold)
			_poly(c, s, [[0, 27], [-13, 20], [-13, 34]], black)                            # bow tie
			_poly(c, s, [[0, 27], [13, 20], [13, 34]], black)
			draw_circle(_p(c, s, 0, 27), 3.4 * s, _c(Color(0.8, 0.2, 0.3), a))
			draw_line(_p(c, s, -22, 72), _p(c, s, -10, 66), gold, 1.6 * s)                # watch chain
			draw_arc(_p(hc, s, 0, -8), 30.0 * s, PI * 1.02, PI * 1.98, 18, _c(Color(0.1, 0.08, 0.1), a), 12.0 * s)   # slicked hair
			_ellipse(_p(hc, s, -6, -2), 7.0 * s, 3.2 * s, _c(Color(0.15, 0.1, 0.1), a))    # moustache
			_ellipse(_p(hc, s, 6, -2), 7.0 * s, 3.2 * s, _c(Color(0.15, 0.1, 0.1), a))
		"stacy":
			var dress := _c(col, a)
			var light := _c(col.lightened(0.2), a)
			_poly(c, s, [[-34, 54], [34, 54], [66, 114], [-66, 114]], light)             # party skirt
			draw_rect(Rect2(_p(c, s, -34, 20), Vector2(68, 14) * s), _c(SKIN, a))        # strapless neckline
			draw_arc(_p(c, s, 0, 34), 34.0 * s, 0.0, PI, 14, dress, 5.0 * s)
			draw_rect(Rect2(_p(c, s, -34, 52), Vector2(68, 7) * s), gold)                 # gold sash
			draw_circle(_p(c, s, 24, 56), 6.0 * s, gold)
			for d in [[-20, 46], [8, 40], [22, 50], [-8, 70], [18, 80], [-30, 92], [0, 100], [34, 102], [-46, 106], [50, 108], [-18, 106]]:
				_star(_p(c, s, d[0], d[1]), 4.2 * s, _c(Color(1, 0.98, 0.8), a))          # sequins
			for k in 5:                                                                  # pearl necklace
				var an := 0.5 + k * 0.55
				draw_circle(_p(c, s, cos(an) * 14.0, 26.0 + sin(an) * 9.0), 2.2 * s, white)
			_star(_p(hc, s, 26, -34), 7.0 * s, gold)                                      # hair clip
		"tux":
			var strap := _c(Color(0.3, 0.3, 0.45), a)
			draw_rect(Rect2(_p(c, s, -23, 20), Vector2(8, 90) * s), strap)               # suspenders
			draw_rect(Rect2(_p(c, s, 15, 20), Vector2(8, 90) * s), strap)
			_poly(c, s, [[0, 28], [-11, 22], [-11, 34]], _c(Color(1.0, 0.5, 0.6), a))     # bow tie
			_poly(c, s, [[0, 28], [11, 22], [11, 34]], _c(Color(1.0, 0.5, 0.6), a))
			draw_circle(_p(c, s, 0, 28), 3.0 * s, _c(Color(0.9, 0.3, 0.45), a))
			draw_line(_p(hc, s, -19, -32), _p(hc, s, -22, 12), _c(Color(0.5, 0.5, 0.6, 0.6), a), 1.3 * s)   # hat elastic
			draw_line(_p(hc, s, 19, -32), _p(hc, s, 22, 12), _c(Color(0.5, 0.5, 0.6, 0.6), a), 1.3 * s)
			_poly(hc, s, [[-20, -33], [20, -33], [4, -84]], _c(Color(0.55, 0.78, 1.0), a))   # party hat
			for d in [[-6, -50], [5, -60], [-1, -42], [8, -44]]:
				draw_circle(_p(hc, s, d[0], d[1]), 3.0 * s, _c(Color(1.0, 0.82, 0.4), a))
			draw_circle(_p(hc, s, 4, -85), 5.0 * s, _c(Color(1.0, 0.8, 0.3), a))
		"stripes":
			var navy := _c(Color(0.25, 0.3, 0.55), a)
			for k in 6:
				draw_rect(Rect2(_p(c, s, -34, 24 + k * 15), Vector2(68, 7) * s), navy)
			var ink := _c(Color(0.15, 0.13, 0.2), a)
			for sx in [-11.0, 11.0]:                                                    # round glasses
				draw_arc(_p(hc, s, sx, -14), 9.0 * s, 0.0, TAU, 16, ink, 2.2 * s)
			draw_line(_p(hc, s, -2, -14), _p(hc, s, 2, -14), ink, 2.0 * s)
			var curl := _c(Color(0.4, 0.22, 0.14), a)
			for k in 7:
				draw_circle(_p(hc, s, -25 + k * 8.3, -34 - (k % 2) * 4), 9.0 * s, curl)   # curly hair
		"disco":
			var dk := _c(col.darkened(0.25), a)
			_poly(c, s, [[-12, 20], [12, 20], [0, 62]], _c(Color(0.62, 0.32, 0.72), a))  # shirt showing
			_poly(c, s, [[-12, 20], [-34, 28], [-18, 70], [0, 62]], dk)                    # lapels
			_poly(c, s, [[12, 20], [34, 28], [18, 70], [0, 62]], dk)
			_star(_p(c, s, 22, 40), 6.0 * s, white)                                        # star pin
			for d in [[-24, 84], [-8, 94], [10, 82], [26, 96], [-30, 104], [4, 106]]:
				draw_circle(_p(c, s, d[0], d[1]), 2.6 * s, _c(Color(1, 1, 0.85, 0.9), a))   # sequins
		"jogger":
			draw_rect(Rect2(_p(c, s, -34, 54), Vector2(68, 9) * s), white)                 # chest stripe
			draw_rect(Rect2(_p(c, s, -34, 66), Vector2(68, 3) * s), _c(Color(1.0, 0.6, 0.7), a))
			draw_arc(_p(c, s, 0, 20), 12.0 * s, 0.1, PI - 0.1, 10, _c(Color(1.0, 0.7, 0.2), a), 4.0 * s)   # neck trim
			draw_arc(_p(hc, s, 0, -8), 28.0 * s, PI * 1.1, PI * 1.9, 14, _c(Color(1.0, 0.55, 0.7), a), 8.0 * s)   # headband
		"hawaii":
			_poly(c, s, [[-14, 20], [14, 20], [0, 50]], white)                             # open collar
			_poly(c, s, [[-14, 20], [-26, 24], [-8, 38]], _c(Color(0.99, 0.93, 0.85), a))
			_poly(c, s, [[14, 20], [26, 24], [8, 38]], _c(Color(0.99, 0.93, 0.85), a))
			var fl := [Color(1, 1, 1), Color(1.0, 0.45, 0.65), Color(0.3, 0.8, 0.8), Color(1, 0.95, 0.5)]
			var n := 0
			for d in [[-24, 52], [-6, 60], [18, 54], [28, 76], [-26, 78], [0, 84], [-14, 100], [18, 102], [34, 98]]:
				var fc: Color = fl[n % fl.size()]
				for k in 5:
					draw_circle(_p(c, s, d[0], d[1]) + Vector2.from_angle(TAU * k / 5.0) * 4.5 * s, 3.2 * s, _c(fc, a))
				draw_circle(_p(c, s, d[0], d[1]), 2.4 * s, _c(Color(1.0, 0.85, 0.3), a))
				n += 1


func _star(ctr: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 8:
		pts.append(ctr + Vector2.from_angle(-PI * 0.5 + k * TAU / 8.0) * (r if k % 2 == 0 else r * 0.38))
	draw_colored_polygon(pts, col)


# ---------- shared character looks (minigames AND the pre-shot conversation portraits use these) ----------

const LOOK_GREY := Color(0.56, 0.58, 0.66)       # Grey: grey hoodie
const LOOK_DOLORES := Color(0.42, 0.64, 0.96)    # Dolores: blue dress
const LOOK_BARTENDER := Color(0.96, 0.95, 0.97)  # Bartender Jackson: white shirt under the waistcoat
const LOOK_STACY := Color(0.56, 0.76, 0.97)      # Party Animal Stacy: light-blue dress
const LOOK_BRIDE := Color(0.99, 0.97, 0.98)      # Ruby The Bride: white gown
const LOOK_PLAYER := Color(0.9, 0.5, 0.35)       # the photographer: orange top


## The bride (Ruby): veil, gown with a pink sash, tiara and bouquet. `a` fades everything (used for blur).
func draw_bride(c: Vector2, s: float, a: float, eyes: int = 0, mouth: int = 0) -> void:
	var white := Color(LOOK_BRIDE.r, LOOK_BRIDE.g, LOOK_BRIDE.b, a)
	var veil := Color(0.93, 0.9, 1.0, 0.55 * a)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-32, -34) * s, c + Vector2(32, -34) * s, c + Vector2(50, 70) * s, c + Vector2(-50, 70) * s]), veil)
	draw_person(c, s, white, a, eyes, mouth)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-30, 58) * s, c + Vector2(30, 58) * s, c + Vector2(58, 112) * s, c + Vector2(-58, 112) * s]), white)
	draw_rect(Rect2(c + Vector2(-34, 52) * s, Vector2(68, 9) * s), Color(1.0, 0.78, 0.86, a))
	draw_arc(c + Vector2(0, 70) * s, 26.0 * s, 0.4, PI - 0.4, 12, Color(0.9, 0.86, 0.9, 0.7 * a), 2.0 * s)
	draw_arc(c + Vector2(0, -8) * s, 30.0 * s, PI * 1.02, PI * 1.98, 16, Color(0.45, 0.28, 0.2, a), 9.0 * s)
	draw_circle(c + Vector2(0, -39) * s, 4.0 * s, Color(1.0, 0.88, 0.4, a))
	draw_circle(c + Vector2(-9, -37) * s, 2.6 * s, Color(1.0, 0.88, 0.4, a))
	draw_circle(c + Vector2(9, -37) * s, 2.6 * s, Color(1.0, 0.88, 0.4, a))
	for k in [[-9, 0, Color(1.0, 0.72, 0.8)], [9, 0, Color(1.0, 0.9, 0.7)], [0, -8, Color(1.0, 0.8, 0.88)], [0, 7, Color(0.98, 0.98, 1.0)]]:
		draw_circle(c + Vector2(k[0], 72 + k[1]) * s, 9.0 * s, Color(k[2].r, k[2].g, k[2].b, a))
	draw_circle(c + Vector2(-2, 76) * s, 3.0 * s, Color(0.4, 0.7, 0.45, a))


func draw_groom(c: Vector2, s: float, a: float) -> void:
	var suit := Color(0.2, 0.22, 0.38, a)
	draw_person(c, s, suit, a)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 20) * s, c + Vector2(13, 20) * s, c + Vector2(0, 68) * s]), Color(0.99, 0.98, 0.98, a))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 20) * s, c + Vector2(-2, 20) * s, c + Vector2(0, 68) * s, c + Vector2(-24, 44) * s]), Color(0.14, 0.15, 0.28, a))
	draw_colored_polygon(PackedVector2Array([c + Vector2(13, 20) * s, c + Vector2(2, 20) * s, c + Vector2(0, 68) * s, c + Vector2(24, 44) * s]), Color(0.14, 0.15, 0.28, a))
	var bow := Color(1.0, 0.7, 0.8, a)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, 28) * s, c + Vector2(-11, 22) * s, c + Vector2(-11, 34) * s]), bow)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, 28) * s, c + Vector2(11, 22) * s, c + Vector2(11, 34) * s]), bow)
	draw_circle(c + Vector2(0, 28) * s, 3.2 * s, Color(0.95, 0.55, 0.7, a))
	draw_circle(c + Vector2(19, 44) * s, 4.5 * s, Color(1.0, 0.8, 0.88, a))
	draw_circle(c + Vector2(19, 44) * s, 2.0 * s, Color(1.0, 0.95, 0.7, a))
	draw_arc(c + Vector2(0, -8) * s, 30.0 * s, PI * 1.0, PI * 2.0, 16, Color(0.2, 0.14, 0.12, a), 11.0 * s)
