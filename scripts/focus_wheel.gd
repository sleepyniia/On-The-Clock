extends "res://scripts/minigame.gd"
## Precision: scroll wheel or Left/Right to pull the subject into focus.

var focus := 0.0
var target := 0.5
var drift_timer := 1.5


func _init() -> void:
	super._init()
	title = "THE FOCUS WHEEL"
	brief = "The VIP's portrait. Get it razor sharp."
	hint = "Mouse wheel or Left/Right to focus  ·  Space / Click to snap"


func _reset() -> void:
	target = randf_range(0.25, 0.75)
	var offset := randf_range(0.3, 0.45) * (1.0 if randf() < 0.5 else -1.0)
	focus = clampf(target + offset, 0.0, 1.0)
	drift_timer = randf_range(1.2, 2.0)


func _tick(delta: float) -> void:
	drift_timer -= delta
	if drift_timer <= 0.0:
		drift_timer = randf_range(1.2, 2.0)
		target = clampf(target + randf_range(-0.12, 0.12), 0.05, 0.95)
	var dir := 0.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		dir += 1.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		dir -= 1.0
	focus = clampf(focus + dir * 0.5 * delta, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if not active or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		focus = clampf(focus + 0.025, 0.0, 1.0)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		focus = clampf(focus - 0.025, 0.0, 1.0)


func evaluate() -> int:
	var err := absf(focus - target)
	if err < 0.04:
		return 2
	if err < 0.12:
		return 1
	return 0


func label_for(q: int) -> String:
	return ["Blurry...", "Soft focus.", "Crisp!"][q]


func _draw() -> void:
	draw_backdrop()
	var blur := minf(absf(focus - target) * 3.0, 1.0)
	var c := Vector2(size.x * 0.5, size.y * 0.45)
	var col := Color(0.25, 0.3, 0.6)
	for i in 8:
		var off := Vector2.from_angle(i * TAU / 8.0) * blur * 38.0
		draw_person(c + off, 2.3, col, 0.14)
	draw_person(c, 2.3, col, lerpf(1.0, 0.35, blur))
	# focus ring meter (shows where the ring is, not where the target is)
	var track := Rect2(size.x * 0.5 - 150.0, size.y - 36.0, 300.0, 8.0)
	draw_rect(track, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(track.position.x + focus * track.size.x - 5.0, track.position.y - 8.0, 10.0, 24.0),
		Color(1, 1, 1, 0.9))
