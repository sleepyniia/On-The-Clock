extends CharacterBody2D
## Top-down photographer. WASD / Arrows to walk, Shift to sprint.
## Floating motion mode + a round collider so the player slides along walls instead of snagging on corners.
## A soft camera speech-bubble floats above the head while exploring (hidden when `enabled` is false).

const WALK := 230.0
const SPRINT := 400.0
const BODY_SCALE := 0.85     # the map art is detailed, so the photographer is a little smaller

var enabled := false
var facing := Vector2.DOWN
var walk_t := 0.0
var sprinting := false
var delivering := false              # all photos kept: bubble pulses and points to the studio
var deliver_target := Vector2.ZERO
var _bubble := StyleBoxFlat.new()


func _init() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var cs := CollisionShape2D.new()
	var sh := CircleShape2D.new()
	sh.radius = 10.0
	cs.shape = sh
	add_child(cs)
	_bubble.set_corner_radius_all(15)
	_bubble.bg_color = Color(1, 0.98, 1, 0.97)
	_bubble.shadow_color = Color(0.5, 0.35, 0.65, 0.3)
	_bubble.shadow_size = 6
	_bubble.shadow_offset = Vector2(0, 3)


func _physics_process(delta: float) -> void:
	var dir := Vector2.ZERO
	if enabled:
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			dir.x += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			dir.x -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			dir.y += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			dir.y -= 1.0
	sprinting = enabled and dir != Vector2.ZERO and Input.is_key_pressed(KEY_SHIFT)
	velocity = dir.normalized() * (SPRINT if sprinting else WALK)
	move_and_slide()
	if dir != Vector2.ZERO:
		facing = dir.normalized()
		walk_t += delta * (1.7 if sprinting else 1.0)
	queue_redraw()


func _draw() -> void:
	var moving := velocity.length() > 5.0
	var bob := sin(walk_t * 14.0) * 1.8 if moving else 0.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * BODY_SCALE)
	draw_circle(Vector2(0, 11), 14.0, Color(0, 0, 0, 0.2))
	draw_circle(Vector2(0, 2 + bob), 13.0, Color(0.85, 0.35, 0.2))
	draw_circle(Vector2(0, -4 + bob), 9.0, Color(0.93, 0.76, 0.62))
	draw_arc(Vector2(0, -5 + bob), 9.0, PI, TAU, 12, Color(0.25, 0.15, 0.1), 5.0)
	var f := facing
	var cam_c := f * 15.0 + Vector2(0, 2 + bob)
	draw_circle(cam_c, 6.5, Color(0.15, 0.15, 0.18))
	draw_circle(cam_c + f * 3.0, 3.0, Color(0.6, 0.8, 0.95))
	if sprinting:
		for k in 3:
			draw_circle(-f * (18.0 + k * 9.0) + Vector2(0, 9), 3.0 - k * 0.7, Color(0.85, 0.8, 0.7, 0.5 - k * 0.15))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if enabled:
		_draw_bubble(moving)


## Soft pastel speech bubble with a little camera in it. No black outlines.
func _draw_bubble(moving: bool) -> void:
	var tm := Time.get_ticks_msec() / 1000.0
	var bob := sin(walk_t * 14.0) * 3.0 if moving else sin(tm * 2.2) * 1.5
	var pulse := 0.5 + 0.5 * sin(tm * 6.0)
	var sc := 1.0 + (0.12 * pulse if delivering else 0.0)
	var c := Vector2(0, -50.0 + bob)   # bubble center, above the head
	draw_set_transform(c, 0.0, Vector2.ONE * sc)
	if delivering:
		draw_circle(Vector2.ZERO, 30.0 + 4.0 * pulse, Color(1.0, 0.85, 0.4, 0.22 + 0.12 * pulse))
	_bubble.bg_color = Color(1.0, 0.96, 0.84, 0.98) if delivering else Color(1, 0.98, 1, 0.97)
	draw_style_box(_bubble, Rect2(Vector2(-25, -19), Vector2(50, 38)))
	# tail pointing down at the head
	draw_colored_polygon(PackedVector2Array([Vector2(-6, 16), Vector2(6, 16), Vector2(0, 26)]), _bubble.bg_color)
	# camera icon
	var body := Color(0.68, 0.56, 0.86)
	draw_rect(Rect2(-5, -12, 10, 5), body)
	draw_circle(Vector2(-4, -9), 2.5, body)
	draw_circle(Vector2(4, -9), 2.5, body)
	draw_circle(Vector2(0, -9), 3.5, body)
	draw_rect(Rect2(-14, -8, 28, 19), body)
	draw_circle(Vector2(-14, -4), 3.0, body)
	draw_circle(Vector2(-14, 8), 3.0, body)
	draw_circle(Vector2(14, -4), 3.0, body)
	draw_circle(Vector2(14, 8), 3.0, body)
	draw_circle(Vector2(0, 2), 7.0, Color(1.0, 0.76, 0.86))
	draw_circle(Vector2(0, 2), 4.2, Color(1.0, 0.93, 0.97))
	draw_circle(Vector2(-1.2, 0.8), 1.4, Color(1, 1, 1))
	draw_circle(Vector2(9, -5), 1.8, Color(1.0, 0.9, 0.5))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# delivery cue: a soft arrow orbiting the player toward the studio
	if delivering:
		var to := (deliver_target - global_position)
		if to.length() > 90.0:
			var d := to.normalized()
			var base := d * (46.0 + 3.0 * pulse) + Vector2(0, -8)
			var perp := d.orthogonal()
			draw_colored_polygon(PackedVector2Array([base + d * 11.0, base - d * 5.0 + perp * 8.0, base - d * 5.0 - perp * 8.0]),
				Color(1.0, 0.8, 0.35, 0.9))
