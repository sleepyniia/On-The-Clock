extends Control
## Base class for all viewfinder minigames.
## Subclasses override _reset(), _tick(), evaluate() and label_for().

var title := ""
var brief := ""
var hint := ""
## If true, a Left-Click also takes the photo (in addition to Space).
var click_snaps := true
var active := false
var t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func start() -> void:
	t = 0.0
	_reset()
	active = true
	queue_redraw()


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


# ---------- shared drawing helpers ----------

func draw_backdrop() -> void:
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


func draw_person(c: Vector2, s: float, col: Color, alpha: float = 1.0, eyes_open: bool = true) -> void:
	draw_rect(Rect2(c + Vector2(-34, 20) * s, Vector2(68, 90) * s), Color(col.r, col.g, col.b, alpha))
	draw_circle(c + Vector2(0, -8) * s, 30.0 * s, Color(0.93, 0.76, 0.62, alpha))
	var ink := Color(0.1, 0.1, 0.12, alpha)
	var ey := c + Vector2(0, -14) * s
	for dx in [-11.0, 11.0]:
		if eyes_open:
			draw_circle(ey + Vector2(dx, 0) * s, 4.5 * s, ink)
		else:
			draw_line(ey + Vector2(dx - 5.0, 0) * s, ey + Vector2(dx + 5.0, 0) * s, ink, 3.0 * s)
	draw_arc(c + Vector2(0, 2) * s, 12.0 * s, 0.3, PI - 0.3, 10, ink, 2.5 * s)
