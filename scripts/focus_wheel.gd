extends "res://scripts/minigame.gd"
## Precision: the subject drifts closer/farther, so the sweet spot keeps moving.
## Hold focus inside the sweet spot for 0.5s to charge a SUPER CRISP bonus.

const SWEET := 0.06        # perfect if |focus - target| < SWEET
const OKAY := 0.14
const SUPER_HOLD := 0.5
const SUPER_TIME := 3.0

var focus := 0.0
var target := 0.5
var hold := 0.0
var was_locked := false
var was_super := false
var pa := 0.0
var pb := 0.0
var _super := false


func _init() -> void:
	super._init()
	set_background("res://assets/wedding_background.png", Vector4(2, 2, 2, 2), 0.7)
	title = "THE FOCUS WHEEL"
	tips = ["The couple drifts closer and farther, so the sweet spot keeps moving.", "Mouse wheel or Left/Right nudges the focus.", "Hold the green ring for half a second for SUPER CRISP (+3s)."]
	brief = "The happy couple steps closer, then back. Chase the focus and hold it."
	hint = "Mouse wheel or Left/Right to focus  ·  green ring = locked  ·  Space / Click to snap"


func _target_at(time: float) -> float:
	return clampf(0.5 + 0.27 * sin(time * 0.6 + pa) + 0.08 * sin(time * 1.7 + pb), 0.04, 0.96)


func _reset() -> void:
	pa = randf() * TAU
	pb = randf() * TAU
	target = _target_at(0.0)
	var offset := randf_range(0.25, 0.4) * (1.0 if randf() < 0.5 else -1.0)
	focus = clampf(target + offset, 0.0, 1.0)
	hold = 0.0
	was_locked = false
	was_super = false


func _locked() -> bool:
	return absf(focus - target) < SWEET


func _tick(delta: float) -> void:
	target = _target_at(t)
	var dir := 0.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		dir += 1.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		dir -= 1.0
	focus = clampf(focus + dir * 0.5 * delta, 0.0, 1.0)
	var locked := _locked()
	if locked:
		hold += delta
	else:
		hold = maxf(0.0, hold - delta * 3.0)
	if locked and not was_locked:
		sfx.emit("lock")
	was_locked = locked
	var sup := hold >= SUPER_HOLD
	if sup and not was_super:
		sfx.emit("ding")
	was_super = sup


func _unhandled_input(event: InputEvent) -> void:
	if not active or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		focus = clampf(focus + 0.025, 0.0, 1.0)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		focus = clampf(focus - 0.025, 0.0, 1.0)


func evaluate() -> int:
	bonus_time = 0.0
	bonus_text = ""
	score_bonus = 0
	_super = false
	var err := absf(focus - target)
	if err < SWEET:
		if hold >= SUPER_HOLD:
			_super = true
			bonus_time = SUPER_TIME
			bonus_text = "SUPER CRISP!"
			score_bonus = 100
		return 2
	if err < OKAY:
		return 1
	return 0


func label_for(q: int) -> String:
	if _super:
		return "SUPER CRISP!"
	return ["Blurry...", "Soft focus.", "Crisp!"][q]


## The happy couple, standing close: bride on the left, groom on the right. `a` fades both (used for blur).
func _draw_couple(c: Vector2, s: float, a: float) -> void:
	draw_bride(c + Vector2(-54, 0) * s, s, a)
	draw_groom(c + Vector2(54, 0) * s, s, a)


func _draw() -> void:
	draw_backdrop()
	var blur := minf(absf(focus - target) * 3.0, 1.0)
	# the subject walks closer / farther as the target shifts
	var sc := 1.9 + (target - 0.5) * 1.4
	var c := Vector2(size.x * 0.5, size.y * 0.42 + (target - 0.5) * 50.0)
	var cs := sc * 0.92   # a touch smaller so the couple fits the frame as they step closer
	for i in 8:
		var off := Vector2.from_angle(i * TAU / 8.0) * blur * 38.0
		_draw_couple(c + off, cs, 0.14)
	_draw_couple(c, cs, lerpf(1.0, 0.35, blur))

	# shutter-lock ring: green when inside the sweet spot, gold when Super Crisp is charged
	var rc := Vector2(size.x * 0.5, size.y * 0.5)
	if not active:
		pass  # snapped: no ring, no LOCK / SUPER CRISP text in the frozen frame or the photo
	elif _locked():
		var charged := hold >= SUPER_HOLD
		var ring := Color(1.0, 0.85, 0.2) if charged else Color(0.2, 0.95, 0.35)
		var pulse := 0.5 + 0.5 * sin(t * 14.0)
		draw_arc(rc, 175.0 + 3.0 * pulse, 0.0, TAU, 64, Color(ring.r, ring.g, ring.b, 0.35), 14.0)
		draw_arc(rc, 175.0, 0.0, TAU, 64, ring, 5.0)
		if not charged:
			var frac := clampf(hold / SUPER_HOLD, 0.0, 1.0)
			draw_arc(rc, 190.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 48, Color(1, 1, 1, 0.9), 4.0)
		var txt := "SUPER CRISP!" if charged else "LOCK"
		draw_string(ThemeDB.fallback_font, rc + Vector2(-120, -190), txt, HORIZONTAL_ALIGNMENT_CENTER, 240, 30, ring)
	else:
		draw_arc(rc, 175.0, 0.0, TAU, 64, Color(1, 1, 1, 0.25), 3.0)

	if photo_mode:
		return
	# focus slider (shows the ring position, not the target)
	var track := Rect2(size.x * 0.5 - 150.0, size.y - 36.0, 300.0, 8.0)
	draw_rect(track, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(track.position.x + focus * track.size.x - 5.0, track.position.y - 8.0, 10.0, 24.0),
		Color(0.2, 0.95, 0.35) if _locked() else Color(1, 1, 1, 0.9))
