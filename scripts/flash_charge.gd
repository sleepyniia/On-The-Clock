extends "res://scripts/minigame.gd"
## Hold & release: charge the flash and let go inside the green sweet spot.
## - The sweet spot glides left/right across the meter and its width breathes (tight <-> forgiving).
## - The gold sliver rides the top edge of the green zone and scales with it.
## - A flickering lamp still gives the zone an occasional extra nudge.
## - A capacitor whine rises with the charge, so you can time it by ear.
## - Blowing out the frame overheats the flash for ~1.5s of play time (also on the retake).

const SfxGen := preload("res://scripts/sfx.gd")

# ---- Difficulty tuning (select the FlashCharge node in main.tscn to edit these in the Inspector) ----
@export_group("Sweet spot")
## How fast the green zone glides across the meter, in meter-widths per second.
@export_range(0.05, 1.5, 0.01) var sweet_spot_move_speed := 0.38
## Narrowest the green zone gets (fraction of the meter). Smaller = harder.
@export_range(0.03, 0.4, 0.005) var sweet_spot_min_width := 0.10
## Widest the green zone gets (fraction of the meter).
@export_range(0.03, 0.5, 0.005) var sweet_spot_max_width := 0.26
## How many full shrink-and-grow breaths per second.
@export_range(0.0, 2.0, 0.01) var sweet_spot_pulse_speed := 0.45
## The gold sliver's width as a fraction of the green zone's current width.
@export_range(0.1, 0.6, 0.01) var gold_fraction := 0.3
@export_group("Tension")
## Speed multiplier applied per retake at the same spot (1.2 = 20% faster on the first retake, 44% on the second).
@export_range(1.0, 2.0, 0.01) var retake_speed_multiplier := 1.2
## Extra drift speed at full charge. 0.5 = the zone moves 50% faster the longer you hold. 0 turns the ramp off.
@export_range(0.0, 2.0, 0.01) var hold_speed_bonus := 0.5

const FULL_TIME := 1.7      # seconds to charge from 0 to 100%
const EDGE_PAD := 0.03      # the zone never touches the ends of the meter
const OK_MARGIN := 0.09     # "a bit dark / bright" band beyond the green zone
const MAX_NUDGE := 0.04     # extra push from the flickering lamp
const NUDGE_SPEED := 0.22   # meter units per second
const FLICKER_TIME := 0.35  # the lamp strobes this long before each nudge
const OVERHEAT_TIME := 1.5
const MAGAZINE_TIME := 5.0

var charge := 0.0
var charging := false
var fired := false
var travel := 0.0           # 0..2 phase; ping-pongs the zone between the two ends
var pulse_phase := 0.0
var attempt := -1           # 0 = first try at this spot, 1 = first retake, ...
var half := 0.13            # current half-width of the green zone
var gold := 0.078           # current width of the gold sliver
var center := 0.5
var nudge := 0.0
var nudge_goal := 0.0
var nudge_timer := 0.8
var flicker_left := 0.0
var overheat_left := 0.0
var smoke: Array = []
var whine: AudioStreamPlayer
var _kind := ""


func _init() -> void:
	super._init()
	set_background("res://assets/alleyway_background.png", Vector4(2, 9, 17, 2), 0.7)
	title = "FLASH CHARGE"
	tips = ["Hold Space or Left-Click to charge, then release in the green.", "The gold sliver is a Magazine Cover (+5s).", "The lamp flickers just before the sweet spot shifts.", "Overcharge and the flash overheats for 1.5s."]
	brief = "Neon Alley after dark. The sweet spot glides and breathes. Catch the gold!"
	hint = "HOLD Space / Left-Click to charge  ·  RELEASE in the green (gold = Magazine Cover)  ·  overcharge = overheat"
	custom_snap = true
	whine = AudioStreamPlayer.new()
	whine.stream = SfxGen.make_whine()
	whine.volume_db = -16.0
	add_child(whine)


func begin_spot() -> void:
	overheat_left = 0.0
	attempt = -1  # _reset() makes this 0 for the first try


func freeze() -> void:
	super.freeze()
	if whine:
		whine.stop()


func _reset() -> void:
	attempt += 1
	charge = 0.0
	charging = false
	fired = false
	travel = randf() * 2.0
	pulse_phase = randf() * TAU
	nudge = 0.0
	nudge_goal = 0.0
	nudge_timer = randf_range(0.6, 1.2)
	flicker_left = 0.0
	smoke.clear()
	_kind = ""
	_update_zone()
	# overheat_left is deliberately NOT reset: a retake still has to wait out the cooldown.


func _speed_mult() -> float:
	var m := pow(retake_speed_multiplier, maxi(attempt, 0))
	return m * (1.0 + hold_speed_bonus * charge)


## Recomputes width, gold sliver and position from the current phases.
func _update_zone() -> void:
	var wmin := minf(sweet_spot_min_width, sweet_spot_max_width)
	var wmax := maxf(sweet_spot_min_width, sweet_spot_max_width)
	var breath := 0.5 + 0.5 * sin(pulse_phase)
	var width := lerpf(wmin, wmax, breath)
	half = width * 0.5
	gold = width * gold_fraction
	# the whole zone (green + gold on top) stays inside the meter
	var lo := half + EDGE_PAD
	var hi := 1.0 - half - gold - EDGE_PAD
	var p := pingpong(travel, 1.0)
	p = p * p * (3.0 - 2.0 * p)  # smoothstep: eases to a stop at each edge instead of snapping around
	center = clampf(lerpf(lo, hi, p) + nudge, lo, hi)


func _pick_nudge_goal() -> void:
	var dir := 1.0 if randf() < 0.5 else -1.0
	if absf(nudge + dir * 0.03) > MAX_NUDGE:
		dir = -dir
	nudge_goal = clampf(nudge + dir * randf_range(0.03, 0.06), -MAX_NUDGE, MAX_NUDGE)


func _tick(delta: float) -> void:
	# glide + breathe (the glide is stretched so move_speed is in meter-widths per second)
	var span := maxf(0.2, 1.0 - 2.0 * half - gold - 2.0 * EDGE_PAD)
	travel += sweet_spot_move_speed * _speed_mult() * delta / span
	pulse_phase += TAU * sweet_spot_pulse_speed * delta

	# ambient light: strobe first (telegraph), then an extra nudge on top of the glide
	if flicker_left > 0.0:
		flicker_left -= delta
		if flicker_left <= 0.0:
			_pick_nudge_goal()
	else:
		nudge_timer -= delta
		if nudge_timer <= 0.0:
			flicker_left = FLICKER_TIME
			nudge_timer = randf_range(1.2, 2.2)
	nudge = move_toward(nudge, nudge_goal, NUDGE_SPEED * delta)
	_update_zone()

	if overheat_left > 0.0:
		overheat_left = maxf(0.0, overheat_left - delta)
		if randf() < 0.7:
			smoke.append({"pos": Vector2(size.x * 0.5 + randf_range(-30.0, 30.0), size.y - 70.0),
				"vel": Vector2(randf_range(-25.0, 25.0), randf_range(-90.0, -50.0)), "age": 0.0})
	for s in smoke:
		s.age += delta
		s.pos += s.vel * delta
	smoke = smoke.filter(func(s): return s.age < 1.2)

	if charging:
		charge = minf(1.0, charge + delta / FULL_TIME)
		if not whine.playing:
			whine.play()
		whine.pitch_scale = 0.6 + charge * 3.4  # 120 Hz -> 800 Hz
		if charge >= 1.0:
			_release()  # overcharged: fires by itself, blown out
	elif whine.playing:
		whine.stop()


func _unhandled_input(event: InputEvent) -> void:
	if not active or fired:
		return
	var is_press := false
	var is_release := false
	if event is InputEventKey and event.keycode == KEY_SPACE and not event.echo:
		is_press = event.pressed
		is_release = not event.pressed
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		is_press = event.pressed
		is_release = not event.pressed
	if is_press and not charging:
		if overheat_left > 0.0:
			sfx.emit("buzz")  # still cooling down
			return
		charging = true
		sfx.emit("lock")
	elif is_release and charging:
		_release()


func _grade() -> String:
	var d := charge - center
	if d > half and d <= half + gold:
		return "magazine"
	if absf(d) <= half:
		return "perfect"
	if d > 0.0:
		return "bright" if d < half + gold + OK_MARGIN else "blown"
	return "dark" if -d < half + OK_MARGIN else "under"


func _release() -> void:
	charging = false
	fired = true
	whine.stop()
	_kind = _grade()
	if _kind == "blown":
		overheat_left = OVERHEAT_TIME
		sfx.emit("pop")
	snap_requested.emit()


func evaluate() -> int:
	bonus_time = 0.0
	bonus_text = ""
	score_bonus = 0
	_kind = _grade()
	match _kind:
		"magazine":
			bonus_time = MAGAZINE_TIME
			bonus_text = "MAGAZINE COVER!"
			score_bonus = 150
			return 2
		"perfect":
			return 2
		"dark", "bright":
			return 1
		_:
			return 0


func label_for(q: int) -> String:
	match _kind:
		"magazine": return "Magazine Cover!"
		"perfect": return "Perfectly lit!"
		"dark": return "A bit dark."
		"bright": return "A bit bright."
		"blown": return "Blown out!"
		_: return "Underexposed."


func _draw() -> void:
	# lit scene (the overlays below decide how much of it you actually see)
	draw_backdrop()
	draw_person(Vector2(size.x * 0.5, size.y * 0.52), 2.3, Color(0.56, 0.58, 0.66), 1.0, 0, 0, 0.0, "hoodie")   # Grey, in a grey hoodie

	# exposure: dark below the sweet spot, white above the gold
	var d := charge - center
	if d < -half:
		var a := 0.88 * clampf((-d - half) / 0.2, 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.08, a))
	_draw_lamp()   # the alley's wall lamp stays lit regardless of exposure
	draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.75, 0.4, 0.16 * charge))  # warms as it charges
	if d > half + gold:
		var w := 0.95 * clampf((d - half - gold) / (OK_MARGIN + 0.05), 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, w))

	# overheat smoke
	for s in smoke:
		var k: float = s.age / 1.2
		draw_circle(s.pos, 14.0 + 40.0 * k, Color(0.55, 0.55, 0.6, 0.55 * (1.0 - k)))

	if photo_mode:
		return
	# power meter
	var bar := Rect2(size.x * 0.5 - 250.0, size.y - 52.0, 500.0, 24.0)
	draw_rect(Rect2(bar.position - Vector2(4, 4), bar.size + Vector2(8, 8)), Color(0, 0, 0, 0.7))
	var ok_l := center - half - OK_MARGIN
	var ok_r := center + half + gold + OK_MARGIN
	draw_rect(Rect2(bar.position.x + ok_l * bar.size.x, bar.position.y, (ok_r - ok_l) * bar.size.x, bar.size.y), Color(0.75, 0.65, 0.2, 0.5))
	draw_rect(Rect2(bar.position.x + (center - half) * bar.size.x, bar.position.y, half * 2.0 * bar.size.x, bar.size.y), Color(0.2, 0.9, 0.35))
	draw_rect(Rect2(bar.position.x + (center + half) * bar.size.x, bar.position.y, gold * bar.size.x, bar.size.y), Color(1.0, 0.82, 0.1))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * charge, bar.size.y)), Color(1, 1, 1, 0.3))
	var kind := _grade()
	var hot := charging and (kind == "perfect" or kind == "magazine")
	draw_rect(Rect2(bar.position.x + charge * bar.size.x - 3.0, bar.position.y - 8.0, 6.0, bar.size.y + 16.0),
		(Color(1.0, 0.85, 0.2) if kind == "magazine" else Color(0.4, 1.0, 0.5)) if hot else Color.WHITE)
	if overheat_left > 0.0:
		draw_rect(bar, Color(0.1, 0.05, 0.05, 0.75))
		draw_string(ThemeDB.fallback_font, Vector2(0, bar.position.y - 14.0), "OVERHEATED!  recharging %.1fs" % overheat_left,
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Color(1, 0.4, 0.25))
	elif charging and kind == "magazine":
		draw_string(ThemeDB.fallback_font, Vector2(0, bar.position.y - 14.0), "MAGAZINE COVER!", HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Color(1, 0.85, 0.2))
	elif not charging and not fired:
		draw_string(ThemeDB.fallback_font, Vector2(0, bar.position.y - 14.0), "HOLD to charge the flash",
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color(1, 1, 1, 0.8))


## The wall lamp in the picture strobes just before it nudges the sweet spot.
## It is part of the scene (so it shows in the photo); only its glow flickers.
func _draw_lamp() -> void:
	var p := bg_point(Vector2(209, 94))   # the lamp bulb, in source-image pixels
	var glow := 0.55
	if flicker_left > 0.0:
		glow = 1.0 if int(flicker_left * 30.0) % 2 == 0 else 0.0
	draw_circle(p, 110.0, Color(1.0, 0.88, 0.5, 0.14 * glow))
	draw_circle(p, 52.0, Color(1.0, 0.9, 0.55, 0.26 * glow))
	draw_circle(p, 20.0, Color(1.0, 0.95, 0.7, 0.35 + 0.5 * glow))
