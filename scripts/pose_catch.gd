extends "res://scripts/minigame.gd"
## Quick reaction on a beat. The performer bobs to a metronome and changes pose on the beat.
## - FAKE-OUTS wind up toward a pose, then shrug / drop / sneeze instead. Snapping on them is Bad.
## - A bonus prop (cool shades, a stray cat, confetti) sometimes shows up: snap the TARGET pose
##   while it is active for a JACKPOT.

const NAMES := ["Arms Up", "Peace Sign", "Thumbs Up", "Hands on Hips"]
const BEAT := 0.5
const PROP_LIFE := 1.7
const JACKPOT_TIME := 5.0

# hand offsets from the shoulder (x mirrored for the left arm), and elbow bend
const NEUTRAL := Vector2(8, 70)
const HANDS := [Vector2(28, -78), Vector2(42, -52), Vector2(52, 8), Vector2(-8, 30)]
const LEFT_HANDS := [Vector2(-28, -78), Vector2(-10, 70), Vector2(-10, 70), Vector2(8, 30)]
const BENDS := [Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), Vector2(30, -6)]

var segs: Array = []     # {type: pose|fake|gap, pose, end, dur}
var total := 1.0
var target := 0
var t0 := 0.0
var last_beat := -1
var last_seg := -1
var prop_left := 0.0
var prop_kind := ""
var prop_cd := 2.0
var confetti: Array = []
var body_col := Color(0.96, 0.95, 0.97)   # white shirt sleeves; the black waistcoat is the "bartender" outfit
var _kind := ""


func _init() -> void:
	super._init()
	set_background("res://assets/bar_background.png", Vector4(16, 2, 2, 23), 0.6)
	title = "POSE CATCH"
	tips = ["Snap when the performer matches the TARGET card.", "Follow the beat dots. They turn gold just before a pose change.", "Fake-outs and sneezes are Bad. A bonus prop with the target pose is a JACKPOT."]
	brief = "A street performer poses on the beat. Snap the TARGET pose. Beware of fake-outs!"
	hint = "Space / Click on the TARGET pose  ·  follow the beat  ·  fakes and sneezes are Bad  ·  prop + target = JACKPOT"


func _reset() -> void:
	var order := [0, 1, 2, 3]
	order.shuffle()
	target = order[randi() % 4]
	segs.clear()
	var fake_end := ["shrug", "drop"]
	for p in order:
		if p == target:
			segs.append({"type": "fake", "pose": target, "end": fake_end[randi() % 2], "dur": 2.0 * BEAT})
			segs.append({"type": "gap", "pose": -1, "end": "", "dur": 0.5 * BEAT})
		segs.append({"type": "pose", "pose": p, "end": "", "dur": 2.0 * BEAT})
		segs.append({"type": "gap", "pose": -1, "end": "", "dur": 0.5 * BEAT})
	# the sneeze bait: winds up toward the target, then sneezes instead
	var at := randi_range(1, segs.size() / 2) * 2
	segs.insert(at, {"type": "fake", "pose": target, "end": "sneeze", "dur": 2.0 * BEAT})
	segs.insert(at + 1, {"type": "gap", "pose": -1, "end": "", "dur": 0.5 * BEAT})
	total = 0.0
	for s in segs:
		total += s.dur
	t0 = randf() * total
	last_beat = -1
	last_seg = -1
	prop_left = 0.0
	prop_kind = ""
	prop_cd = 1.5
	confetti.clear()


## What the performer is doing right now.
## Returns {kind: pose|windup|shrug|drop|sneeze|gap, pose: int, amt: float, remain: float, idx: int}
func _now() -> Dictionary:
	var tt := fposmod(t + t0, total)
	var acc := 0.0
	for i in segs.size():
		var s: Dictionary = segs[i]
		if tt < acc + s.dur:
			var local: float = tt - acc
			var remain: float = s.dur - local
			match s.type:
				"pose":
					return {"kind": "pose", "pose": s.pose, "amt": 1.0, "remain": remain, "idx": i}
				"fake":
					if local < BEAT:
						return {"kind": "windup", "pose": s.pose, "amt": clampf(local / (BEAT * 0.8), 0.0, 1.0) * 0.85, "remain": remain, "idx": i}
					return {"kind": s.end, "pose": -1, "amt": 1.0, "remain": remain, "idx": i}
				_:
					return {"kind": "gap", "pose": -1, "amt": 0.0, "remain": remain, "idx": i}
		acc += s.dur
	return {"kind": "gap", "pose": -1, "amt": 0.0, "remain": 0.0, "idx": 0}


func _tick(delta: float) -> void:
	var beat := int((t + t0) / BEAT)
	if beat != last_beat:
		last_beat = beat
		sfx.emit("tick")
	var now := _now()
	if now.idx != last_seg:
		last_seg = now.idx
		var s: Dictionary = segs[now.idx]
		# a bonus prop sometimes arrives together with the target pose (or randomly elsewhere)
		if prop_left <= 0.0 and prop_cd <= 0.0 and s.type == "pose":
			var chance := 0.55 if s.pose == target else 0.15
			if randf() < chance:
				prop_kind = ["shades", "cat", "confetti"][randi() % 3]
				prop_left = PROP_LIFE
				prop_cd = 3.0
				sfx.emit("squeak" if prop_kind == "cat" else "pop")
				if prop_kind == "confetti":
					for i in 36:
						confetti.append({"pos": Vector2(randf_range(0.0, size.x), -10.0),
							"vel": Vector2(randf_range(-40.0, 40.0), randf_range(120.0, 300.0)),
							"col": Color.from_hsv(randf(), 0.8, 1.0), "age": 0.0})
	prop_cd -= delta
	if prop_left > 0.0:
		prop_left -= delta
	for c in confetti:
		c.age += delta
		c.pos += c.vel * delta
	confetti = confetti.filter(func(c): return c.age < 2.2)


func evaluate() -> int:
	bonus_time = 0.0
	bonus_text = ""
	score_bonus = 0
	var now := _now()
	_kind = now.kind
	match now.kind:
		"pose":
			if now.pose == target:
				if prop_left > 0.0:
					_kind = "jackpot"
					bonus_time = JACKPOT_TIME
					bonus_text = "JACKPOT!"
					score_bonus = 150
				return 2
			return 1
		"gap":
			return 1
		_:  # windup, shrug, drop, sneeze: all fake-outs (the sneeze is the funny one)
			return 0


func label_for(q: int) -> String:
	match _kind:
		"jackpot": return "JACKPOT!"
		"pose": return "Perfect pose!" if q == 2 else "Wrong pose."
		"gap": return "Caught between poses."
		"sneeze": return "Blunder! Mid-sneeze."
		_: return "Fake-out! Fooled you."


func _draw() -> void:
	draw_backdrop()
	var now := _now()
	var beat_phase := fposmod(t + t0, BEAT) / BEAT
	var bob := absf(sin(beat_phase * PI)) * -7.0
	var c := Vector2(size.x * 0.5, size.y * 0.5 + bob)
	_draw_performer(c, 2.2, now)
	_draw_prop(c, 2.2)
	for cf in confetti:
		draw_rect(Rect2(cf.pos, Vector2(8, 12)), cf.col)
	if photo_mode:
		return   # keep the performer, props and confetti; drop the labels, cue card and beat dots
	if now.kind == "sneeze":
		draw_string(ThemeDB.fallback_font, c + Vector2(-120, -170), "ACHOOO!", HORIZONTAL_ALIGNMENT_CENTER, 240, 40, Color(0.9, 0.2, 0.2))
	if prop_left > 0.0:
		var a := clampf(prop_left / 0.4, 0.0, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(0, 150), "BONUS PROP!", HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, Color(1, 0.85, 0.2, a))

	# target cue card
	var cx := size.x * 0.5
	draw_rect(Rect2(cx - 150.0, 6.0, 300.0, 124.0), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(cx - 150.0, 6.0, 300.0, 124.0), Color(1, 0.85, 0.3), false, 3.0)
	_draw_performer(Vector2(cx - 80.0, 62.0), 0.5, {"kind": "pose", "pose": target, "amt": 1.0})
	draw_string(ThemeDB.fallback_font, Vector2(cx - 20.0, 44.0), "TARGET", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.85, 0.3))
	draw_string(ThemeDB.fallback_font, Vector2(cx - 20.0, 76.0), NAMES[target], HORIZONTAL_ALIGNMENT_LEFT, 160, 26, Color.WHITE)

	# beat indicator: 4 dots, the current one pulses, gold when a change is imminent
	var bi := int((t + t0) / BEAT) % 4
	var imminent: bool = now.remain < BEAT * 0.55
	for i in 4:
		var p := Vector2(cx - 54.0 + i * 36.0, size.y - 30.0)
		var on := i == bi
		var col := Color(1, 1, 1, 0.25)
		if on:
			col = Color(1, 0.85, 0.2) if imminent else Color(1, 1, 1, 0.95)
		draw_circle(p, 9.0 + (5.0 * (1.0 - beat_phase) if on else 0.0), col)


func _arm(sh: Vector2, hand: Vector2, bend: Vector2, s: float) -> void:
	var elbow := (sh + hand) * 0.5 + bend * s
	var col := body_col.darkened(0.15)
	draw_line(sh, elbow, col, 13.0 * s)
	draw_line(elbow, hand, col, 13.0 * s)
	draw_circle(hand, 8.0 * s, Color(0.93, 0.76, 0.62))


func _draw_performer(c: Vector2, s: float, now: Dictionary) -> void:
	var kind: String = now.kind
	var pose: int = now.pose
	var amt: float = now.amt
	var skin := Color(0.93, 0.76, 0.62)
	var l := c + Vector2(-34, 32) * s
	var r := c + Vector2(34, 32) * s
	var eyes := 0
	var mouth := 0
	var dip := 0.0
	var lh := Vector2(-NEUTRAL.x, NEUTRAL.y)
	var rh := NEUTRAL
	var bend_l := Vector2.ZERO
	var bend_r := Vector2.ZERO
	match kind:
		"pose", "windup":
			if pose >= 0:
				lh = lh.lerp(LEFT_HANDS[pose], amt)
				rh = rh.lerp(HANDS[pose], amt)
				bend_r = BENDS[pose] * amt
				bend_l = Vector2(-BENDS[pose].x, BENDS[pose].y) * amt
				mouth = 2
		"shrug":
			lh = Vector2(-34, 6)
			rh = Vector2(34, 6)
			bend_l = Vector2(0, 16)
			bend_r = Vector2(0, 16)
			mouth = 1
		"drop":
			dip = 10.0
			mouth = 1
		"sneeze":
			eyes = 2
			mouth = 2
			dip = 14.0
			lh = Vector2(-48, -30)
			rh = Vector2(-26, dip - 20.0)
	_arm(l, l + lh * s, bend_l, s)
	_arm(r, r + rh * s, bend_r, s)
	draw_person(c, s, body_col, 1.0, eyes, mouth, dip, "bartender")   # Bartender Jackson
	if kind == "sneeze":
		_arm(r, r + rh * s, bend_r, s)  # hand in front of the face
		for k in 3:
			draw_circle(c + Vector2(26 + k * 14, 18 + dip + k * 9) * s, 3.5 * s, Color(0.7, 0.9, 1.0, 0.8))
	# fingers (drawn once the hand is nearly there)
	if amt > 0.7 and (kind == "pose" or kind == "windup"):
		var h := r + rh * s
		if pose == 1:
			draw_line(h, h + Vector2(-7, -26) * s, skin, 6.0 * s)
			draw_line(h, h + Vector2(8, -26) * s, skin, 6.0 * s)
		elif pose == 2:
			draw_line(h, h + Vector2(0, -24) * s, skin, 7.0 * s)


func _draw_prop(c: Vector2, s: float) -> void:
	if prop_left <= 0.0:
		return
	var pulse := 0.5 + 0.5 * sin(t * 12.0)
	match prop_kind:
		"shades":
			var ey := c + Vector2(0, -14) * s
			var ink := Color(0.05, 0.05, 0.08)
			for dx in [-11.0, 11.0]:
				draw_rect(Rect2(ey + Vector2(dx - 8.0, -6.0) * s, Vector2(16, 11) * s), ink)
			draw_line(ey + Vector2(-3, -2) * s, ey + Vector2(3, -2) * s, ink, 2.5 * s)
			draw_circle(ey + Vector2(-16, -26) * s, 4.0 * s, Color(1, 1, 1, 0.5 + 0.4 * pulse))
		"cat":
			var p := Vector2(size.x * 0.5 + 250.0, size.y * 0.66)
			var fur := Color(0.95, 0.6, 0.2)
			draw_circle(p + Vector2(0, 30), 36.0, fur)
			draw_circle(p + Vector2(0, -16), 24.0, fur)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-22, -28), p + Vector2(-10, -50), p + Vector2(-2, -32)]), fur)
			draw_colored_polygon(PackedVector2Array([p + Vector2(22, -28), p + Vector2(10, -50), p + Vector2(2, -32)]), fur)
			draw_circle(p + Vector2(-8, -18), 3.0, Color(0.1, 0.1, 0.1))
			draw_circle(p + Vector2(8, -18), 3.0, Color(0.1, 0.1, 0.1))
			draw_arc(p + Vector2(40, 36), 28.0, -PI * 0.6, PI * 0.5 + sin(t * 4.0) * 0.4, 12, fur, 8.0)
		_:
			pass  # confetti is drawn from the particle list
