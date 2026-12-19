extends Control
## ON THE CLOCK - game flow: title -> (brief -> viewfinder -> snap -> keep/retake) x N -> VIP review.
## The whole UI is built in code so the scene file stays tiny.

signal shutter_fired  ## Hook for sound/analytics. Drop a file at SHUTTER_SFX to hear it.

const SLOTS := 5
const START_TIME := 100.0
const RETAKE_PENALTY := 10.0
const LOW_TIME := 20.0
const BRIEF_TIME := 2.0
const AREA := Rect2(80, 80, 1120, 520)
const SHUTTER_SFX := "res://assets/shutter.wav"

enum State { TITLE, BRIEF, PLAY, SNAP, RESULT, REVIEW }

const MINIGAMES := [
	preload("res://scripts/focus_wheel.gd"),
	preload("res://scripts/photobomb.gd"),
	preload("res://scripts/blinking_curse.gd"),
]
const MINIGAME_NAMES := ["Focus Wheel", "Photobomb Dodge", "Blinking Curse"]
const Q_NAMES := ["BAD", "OKAY", "PERFECT"]
const Q_COLORS := [Color(0.8, 0.15, 0.15), Color(0.75, 0.55, 0.0), Color(0.1, 0.6, 0.25)]

var state := State.TITLE
var time_left := START_TIME
var brief_left := 0.0
var photos: Array = []      # each: {tex: ImageTexture, q: int, label: String}
var sequence: Array = []
var pending: Dictionary = {}
var retakes := 0
var last_practice := -1
var minigames: Array = []
var current = null          # active minigame node (untyped: scripts add their own methods)

# UI nodes
var world: Control
var frame: Control
var clock_label: Label
var hint_label: Label
var info_label: Label
var slot_frames: Array = []
var slot_tex: Array = []
var brief_card: Control
var brief_shot: Label
var brief_title: Label
var brief_text: Label
var result_panel: Control
var polaroid: Control
var res_photo: TextureRect
var res_caption: Label
var res_quality: Label
var res_slot: Label
var flash: ColorRect
var shutter_player: AudioStreamPlayer
var title_screen: Control
var review_screen: Control
var vip
var cell_frames: Array = []
var cell_tex: Array = []
var cell_caps: Array = []
var review_title: Label
var review_text: Label
var review_stamp: Label
var review_buttons: Control


# ------------------------------------------------------------------ setup

func _ready() -> void:
	randomize()
	_build_ui()
	_show_title()


func _label(text: String, px: int, color: Color = Color.WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _rect(pos: Vector2, sz: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _at(c: Control, pos: Vector2, sz: Vector2) -> Control:
	c.position = pos
	c.size = sz
	return c


func _button(text: String, pos: Vector2, sz: Vector2, px: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE  # so Space can never "press" a button
	b.add_theme_font_size_override("font_size", px)
	b.pressed.connect(cb)
	return b


func _plain_control(pos: Vector2, sz: Vector2) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return _at(c, pos, sz)


func _build_ui() -> void:
	add_child(_rect(Vector2.ZERO, Vector2(1280, 720), Color(0.07, 0.07, 0.09)))

	world = _plain_control(Vector2.ZERO, Vector2(1280, 720))
	add_child(world)

	for s in MINIGAMES:
		var m = s.new()
		m.position = AREA.position
		m.size = AREA.size
		m.clip_contents = true
		m.visible = false
		world.add_child(m)
		minigames.append(m)

	# Viewfinder frame, drawn on top of the minigame
	frame = _plain_control(AREA.position, AREA.size)
	frame.draw.connect(_draw_frame)
	world.add_child(frame)

	# HUD: clock (top-left), portfolio (top-right), hint (bottom)
	clock_label = _label("1:40", 52)
	_at(clock_label, Vector2(30, 12), Vector2(320, 62))
	clock_label.pivot_offset = Vector2(0, 31)
	world.add_child(clock_label)

	var x0 := 1280.0 - 30.0 - SLOTS * 50.0
	for i in SLOTS:
		var f := _rect(Vector2(x0 + i * 50.0, 14), Vector2(42, 52), Color(0.3, 0.3, 0.34))
		f.add_child(_rect(Vector2(4, 4), Vector2(34, 34), Color(0.15, 0.15, 0.18)))
		var t := TextureRect.new()
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		_at(t, Vector2(4, 4), Vector2(34, 34))
		f.add_child(t)
		world.add_child(f)
		slot_frames.append(f)
		slot_tex.append(t)

	hint_label = _label("", 24, Color(0.9, 0.9, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	_at(hint_label, Vector2(0, 616), Vector2(1280, 36))
	world.add_child(hint_label)
	info_label = _label("", 18, Color(0.6, 0.6, 0.65), HORIZONTAL_ALIGNMENT_CENTER)
	_at(info_label, Vector2(0, 662), Vector2(1280, 28))
	world.add_child(info_label)

	_build_brief_card()
	_build_result_panel()

	flash = _rect(Vector2.ZERO, Vector2(1280, 720), Color(1, 1, 1, 0))
	add_child(flash)

	shutter_player = AudioStreamPlayer.new()
	if ResourceLoader.exists(SHUTTER_SFX):
		shutter_player.stream = load(SHUTTER_SFX)
	add_child(shutter_player)

	_build_review_screen()
	_build_title_screen()


func _build_brief_card() -> void:
	brief_card = _plain_control(AREA.position, AREA.size)
	var dim := _rect(Vector2.ZERO, AREA.size, Color(0, 0, 0, 0.78))
	brief_card.add_child(dim)
	var card := _rect(Vector2(260, 150), Vector2(600, 220), Color(0.96, 0.94, 0.88))
	brief_card.add_child(card)
	brief_shot = _label("", 22, Color(0.5, 0.3, 0.1), HORIZONTAL_ALIGNMENT_CENTER)
	_at(brief_shot, Vector2(0, 20), Vector2(600, 30))
	card.add_child(brief_shot)
	brief_title = _label("", 44, Color(0.1, 0.1, 0.15), HORIZONTAL_ALIGNMENT_CENTER)
	_at(brief_title, Vector2(0, 60), Vector2(600, 56))
	card.add_child(brief_title)
	brief_text = _label("", 26, Color(0.25, 0.25, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
	_at(brief_text, Vector2(30, 130), Vector2(540, 70))
	card.add_child(brief_text)
	brief_card.visible = false
	world.add_child(brief_card)


func _build_result_panel() -> void:
	result_panel = _plain_control(AREA.position, AREA.size)
	result_panel.add_child(_rect(Vector2.ZERO, AREA.size, Color(0, 0, 0, 0.6)))

	polaroid = _plain_control(Vector2(100, 70), Vector2(400, 380))
	polaroid.pivot_offset = Vector2(200, 190)
	polaroid.add_child(_rect(Vector2.ZERO, Vector2(400, 380), Color(0.98, 0.97, 0.93)))
	res_photo = TextureRect.new()
	res_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	res_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_at(res_photo, Vector2(20, 20), Vector2(360, 167))
	polaroid.add_child(res_photo)
	res_caption = _label("", 44, Color(0.1, 0.1, 0.15), HORIZONTAL_ALIGNMENT_CENTER)
	_at(res_caption, Vector2(0, 205), Vector2(400, 60))
	polaroid.add_child(res_caption)
	res_quality = _label("", 26, Color.BLACK, HORIZONTAL_ALIGNMENT_CENTER)
	_at(res_quality, Vector2(0, 275), Vector2(400, 36))
	polaroid.add_child(res_quality)
	res_slot = _label("", 20, Color(0.45, 0.45, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	_at(res_slot, Vector2(0, 328), Vector2(400, 30))
	polaroid.add_child(res_slot)
	polaroid.rotation = -0.04
	result_panel.add_child(polaroid)

	var keep := _button("KEEP  (K)", Vector2(600, 120), Vector2(380, 100), 34, _keep)
	keep.modulate = Color(0.7, 1.0, 0.75)
	result_panel.add_child(keep)
	var retake := _button("RETAKE  (R)   -%ds" % int(RETAKE_PENALTY), Vector2(600, 250), Vector2(380, 100), 30, _retake)
	retake.modulate = Color(1.0, 0.75, 0.7)
	result_panel.add_child(retake)
	var note := _label("Retake discards this shot and burns %d seconds off the clock. The clock is still running!" % int(RETAKE_PENALTY),
		18, Color(0.8, 0.8, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	_at(note, Vector2(600, 370), Vector2(380, 70))
	result_panel.add_child(note)
	result_panel.visible = false
	world.add_child(result_panel)


func _build_title_screen() -> void:
	title_screen = _plain_control(Vector2.ZERO, Vector2(1280, 720))
	var bg := _rect(Vector2.ZERO, Vector2(1280, 720), Color(0.07, 0.07, 0.09))
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(bg)
	var t := _label("ON THE CLOCK", 104, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
	_at(t, Vector2(0, 80), Vector2(1280, 130))
	title_screen.add_child(t)
	var s := _label("Countdown 2026  -  the VIP client is waiting", 30, Color(0.8, 0.8, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	_at(s, Vector2(0, 205), Vector2(1280, 40))
	title_screen.add_child(s)
	var body := _label("Fill all %d slots of the portfolio before the clock hits 0:00.\nAfter each snap, KEEP the photo or RETAKE it - a retake costs %d seconds.\n\nSnap with SPACE or LEFT-CLICK." % [SLOTS, int(RETAKE_PENALTY)],
		26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_at(body, Vector2(240, 280), Vector2(800, 170))
	title_screen.add_child(body)
	title_screen.add_child(_button("START SHOOT", Vector2(450, 470), Vector2(380, 80), 36, _start_game.bind(-1)))
	var pl := _label("Playtest one minigame (full run):", 20, Color(0.6, 0.6, 0.65), HORIZONTAL_ALIGNMENT_CENTER)
	_at(pl, Vector2(0, 580), Vector2(1280, 28))
	title_screen.add_child(pl)
	for i in MINIGAMES.size():
		title_screen.add_child(_button(MINIGAME_NAMES[i], Vector2(310 + i * 230, 615), Vector2(210, 50), 22, _start_game.bind(i)))
	add_child(title_screen)


func _build_review_screen() -> void:
	review_screen = _plain_control(Vector2.ZERO, Vector2(1280, 720))
	var bg := _rect(Vector2.ZERO, Vector2(1280, 720), Color(0.12, 0.1, 0.14))
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	review_screen.add_child(bg)

	vip = load("res://scripts/vip.gd").new()
	vip.position = Vector2(90, 110)
	vip.scale = Vector2(1.7, 1.7)
	review_screen.add_child(vip)

	review_title = _label("", 46, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_at(review_title, Vector2(20, 490), Vector2(450, 120))
	review_screen.add_child(review_title)
	review_text = _label("", 20, Color(0.85, 0.85, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	_at(review_text, Vector2(30, 600), Vector2(430, 100))
	review_screen.add_child(review_text)

	# the binder
	review_screen.add_child(_rect(Vector2(490, 70), Vector2(660, 545), Color(0.35, 0.2, 0.12)))
	review_screen.add_child(_rect(Vector2(504, 84), Vector2(632, 517), Color(0.93, 0.9, 0.82)))
	for i in SLOTS:
		var f := _rect(Vector2(520 + (i % 2) * 300, 100 + (i / 2) * 165), Vector2(280, 150), Color(0, 0, 0, 0.12))
		var t := TextureRect.new()
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_at(t, Vector2(10, 10), Vector2(260, 121))
		f.add_child(t)
		var c := _label("", 20, Color(0.1, 0.1, 0.15), HORIZONTAL_ALIGNMENT_CENTER)
		_at(c, Vector2(0, 124), Vector2(280, 26))
		f.add_child(c)
		f.pivot_offset = Vector2(140, 75)
		review_screen.add_child(f)
		cell_frames.append(f)
		cell_tex.append(t)
		cell_caps.append(c)

	review_stamp = _label("", 62, Color.RED, HORIZONTAL_ALIGNMENT_CENTER)
	review_stamp.add_theme_constant_override("outline_size", 10)
	review_stamp.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_at(review_stamp, Vector2(490, 380), Vector2(660, 90))
	review_stamp.pivot_offset = Vector2(330, 45)
	review_stamp.rotation = -0.18
	review_screen.add_child(review_stamp)

	review_buttons = _plain_control(Vector2(490, 628), Vector2(660, 70))
	review_buttons.add_child(_button("PLAY AGAIN", Vector2(0, 0), Vector2(320, 64), 28, func(): _start_game(last_practice)))
	review_buttons.add_child(_button("TITLE", Vector2(340, 0), Vector2(320, 64), 28, _show_title))
	review_screen.add_child(review_buttons)
	add_child(review_screen)


# ------------------------------------------------------------------ flow

func _show_title() -> void:
	state = State.TITLE
	current = null
	for m in minigames:
		m.freeze()
		m.visible = false
	brief_card.visible = false
	result_panel.visible = false
	review_screen.visible = false
	title_screen.visible = true
	time_left = START_TIME
	photos.clear()
	_update_slots()
	_update_clock()


func _start_game(practice: int) -> void:
	last_practice = practice
	title_screen.visible = false
	review_screen.visible = false
	time_left = START_TIME
	photos.clear()
	retakes = 0
	sequence = _make_sequence(practice)
	_update_slots()
	_begin_shot()


func _make_sequence(practice: int) -> Array:
	var seq := []
	var last := -1
	for i in SLOTS:
		if practice >= 0:
			seq.append(practice)
			continue
		var n := randi() % MINIGAMES.size()
		while n == last:
			n = randi() % MINIGAMES.size()
		seq.append(n)
		last = n
	return seq


func _begin_shot() -> void:
	var idx: int = sequence[photos.size()]
	current = minigames[idx]
	for m in minigames:
		m.freeze()
		m.visible = false
	result_panel.visible = false
	brief_shot.text = "SHOT %d OF %d" % [photos.size() + 1, SLOTS]
	brief_title.text = current.title
	brief_text.text = current.brief
	brief_card.visible = true
	hint_label.text = ""
	info_label.text = "Retakes so far: %d" % retakes
	brief_left = BRIEF_TIME
	state = State.BRIEF


func _begin_play() -> void:
	brief_card.visible = false
	result_panel.visible = false
	current.visible = true
	current.start()
	hint_label.text = current.hint
	state = State.PLAY


func _process(delta: float) -> void:
	if state in [State.BRIEF, State.PLAY, State.SNAP, State.RESULT]:
		time_left -= delta
		if time_left <= 0.0:
			time_left = 0.0
			_update_clock()
			_end_game()
			return
		if state == State.BRIEF:
			brief_left -= delta
			if brief_left <= 0.0:
				_begin_play()
	_update_clock()
	frame.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if state == State.PLAY:
		var snap := false
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
			snap = true
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and current.click_snaps:
			snap = true
		if snap:
			_snap()
	elif state == State.RESULT:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_K or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				_keep()
			elif event.keycode == KEY_R:
				_retake()


func _snap() -> void:
	state = State.SNAP
	var q: int = current.evaluate()
	current.freeze()
	hint_label.text = ""
	_play_shutter()
	await RenderingServer.frame_post_draw
	if state != State.SNAP:
		return
	# Capture the live viewfinder (minigame + frame overlay), before the flash is drawn.
	var img := get_viewport().get_texture().get_image()
	var sc := Vector2(img.get_size()) / get_viewport_rect().size
	var region := Rect2i(Vector2i(AREA.position * sc), Vector2i(AREA.size * sc))
	var tex := ImageTexture.create_from_image(img.get_region(region))
	pending = {"tex": tex, "q": q, "label": current.label_for(q)}
	_do_flash()
	_do_shake()
	await get_tree().create_timer(0.4).timeout
	if state != State.SNAP:
		return
	_show_result()


func _show_result() -> void:
	state = State.RESULT
	res_photo.texture = pending.tex
	res_caption.text = pending.label
	var q: int = pending.q
	res_quality.text = Q_NAMES[q]
	res_quality.add_theme_color_override("font_color", Q_COLORS[q])
	res_slot.text = "Portfolio slot %d of %d" % [photos.size() + 1, SLOTS]
	result_panel.visible = true
	hint_label.text = "K / Enter: Keep      R: Retake (-%ds)" % int(RETAKE_PENALTY)
	polaroid.scale = Vector2(0.6, 0.6)
	create_tween().tween_property(polaroid, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _keep() -> void:
	if state != State.RESULT:
		return
	photos.append(pending)
	_update_slots()
	if photos.size() >= SLOTS:
		_end_game()
	else:
		_begin_shot()


func _retake() -> void:
	if state != State.RESULT:
		return
	retakes += 1
	time_left -= RETAKE_PENALTY
	_float_text("-%ds" % int(RETAKE_PENALTY))
	info_label.text = "Retakes so far: %d" % retakes
	_begin_play()  # straight back to the same minigame; the clock never stopped


func _end_game() -> void:
	if state == State.REVIEW:
		return
	state = State.REVIEW
	for m in minigames:
		m.freeze()
	brief_card.visible = false
	result_panel.visible = false
	hint_label.text = ""
	_run_review()


# ------------------------------------------------------------------ review

func _ending_id() -> String:
	if photos.size() < SLOTS:
		return "empty"
	var perfect := 0
	var bad := 0
	for p in photos:
		if p.q == 2:
			perfect += 1
		elif p.q == 0:
			bad += 1
	var need := ceili(SLOTS * 0.6)
	if perfect >= need:
		return "dream"
	if bad >= need:
		return "genius"
	return "safe"


func _ending_info(id: String) -> Dictionary:
	match id:
		"dream":
			return {"title": "DREAM DEAL", "color": Color(1, 0.82, 0.2), "mood": 1,
				"text": "\"Flawless. Name your price.\" The VIP is already drafting the contract."}
		"genius":
			return {"title": "ACCIDENTAL GENIUS", "color": Color(0.8, 0.5, 1.0), "mood": 2,
				"text": "\"So bold. So blurry. A statement on modern life!\" It's a gallery show now."}
		"safe":
			return {"title": "PLAY IT SAFE", "color": Color(0.4, 0.75, 1.0), "mood": 0,
				"text": "\"...Fine. Can you do headshots? Here's your intern ID badge.\""}
		_:
			return {"title": "EMPTY BINDER", "color": Color(1, 0.25, 0.25), "mood": 3,
				"text": "Midnight strikes. The VIP walks out with %d of %d slots filled." % [photos.size(), SLOTS]}


func _run_review() -> void:
	review_screen.visible = true
	review_title.text = ""
	review_text.text = ""
	review_stamp.text = ""
	review_buttons.visible = false
	vip.set_mood(0)
	for i in SLOTS:
		cell_frames[i].color = Color(0, 0, 0, 0.12)
		cell_frames[i].rotation = 0.0
		cell_tex[i].texture = null
		cell_caps[i].text = "empty"
		cell_caps[i].add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	await get_tree().create_timer(0.8).timeout
	for i in photos.size():
		var p: Dictionary = photos[i]
		cell_frames[i].color = Color(0.99, 0.98, 0.94)
		cell_frames[i].rotation = randf_range(-0.03, 0.03)
		cell_tex[i].texture = p.tex
		cell_caps[i].text = p.label
		cell_caps[i].add_theme_color_override("font_color", Q_COLORS[p.q])
		vip.set_mood([2, 0, 1][p.q])
		var tw := create_tween()
		cell_frames[i].scale = Vector2(1.15, 1.15)
		tw.tween_property(cell_frames[i], "scale", Vector2.ONE, 0.2)
		await get_tree().create_timer(0.8).timeout
	var info := _ending_info(_ending_id())
	vip.set_mood(info.mood)
	review_title.text = info.title
	review_title.add_theme_color_override("font_color", info.color)
	review_text.text = info.text
	review_stamp.text = info.title
	review_stamp.add_theme_color_override("font_color", info.color)
	review_stamp.scale = Vector2(3, 3)
	review_stamp.modulate.a = 0.0
	var st := create_tween().set_parallel(true)
	st.tween_property(review_stamp, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	st.tween_property(review_stamp, "modulate:a", 1.0, 0.15)
	await get_tree().create_timer(0.3).timeout
	_do_shake_node(review_screen)
	review_buttons.visible = true


# ------------------------------------------------------------------ juice & HUD

func _play_shutter() -> void:
	shutter_fired.emit()
	if shutter_player.stream:
		shutter_player.play()


func _do_flash() -> void:
	flash.color = Color(1, 1, 1, 0.95)
	create_tween().tween_property(flash, "color:a", 0.0, 0.4)


func _do_shake() -> void:
	_do_shake_node(world)


func _do_shake_node(n: Control) -> void:
	var tw := create_tween()
	for i in 6:
		tw.tween_property(n, "position", Vector2(randf_range(-9, 9), randf_range(-9, 9)), 0.03)
	tw.tween_property(n, "position", Vector2.ZERO, 0.04)


func _float_text(text: String) -> void:
	var l := _label(text, 40, Color(1, 0.3, 0.3))
	_at(l, Vector2(190, 18), Vector2(160, 50))
	world.add_child(l)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", 60.0, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9)
	tw.chain().tween_callback(l.queue_free)


func _update_clock() -> void:
	var secs := int(ceil(time_left))
	clock_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	var live: bool = state != State.TITLE and state != State.REVIEW
	if live and time_left <= LOW_TIME:
		var rate := 2.0 if time_left > 8.0 else 4.0
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * rate)
		clock_label.add_theme_color_override("font_color", Color(1, 0.15, 0.15).lerp(Color(1, 0.7, 0.7), pulse * 0.6))
		clock_label.scale = Vector2.ONE * (1.0 + 0.1 * pulse)
	else:
		clock_label.add_theme_color_override("font_color", Color.WHITE)
		clock_label.scale = Vector2.ONE


func _update_slots() -> void:
	for i in SLOTS:
		var f: ColorRect = slot_frames[i]
		var t: TextureRect = slot_tex[i]
		if i < photos.size():
			f.color = Color(0.98, 0.97, 0.93)
			t.texture = photos[i].tex
		else:
			f.color = Color(0.3, 0.3, 0.34)
			t.texture = null


func _draw_frame() -> void:
	var s := frame.size
	var col := Color(1, 1, 1, 0.85)
	frame.draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.2), false, 2.0)
	for p: Vector2 in [Vector2.ZERO, Vector2(s.x, 0), Vector2(0, s.y), s]:
		var dx := 1.0 if p.x == 0.0 else -1.0
		var dy := 1.0 if p.y == 0.0 else -1.0
		frame.draw_line(p, p + Vector2(dx * 42.0, 0), col, 4.0)
		frame.draw_line(p, p + Vector2(0, dy * 42.0), col, 4.0)
	var c := s * 0.5
	frame.draw_line(c - Vector2(14, 0), c + Vector2(14, 0), Color(1, 1, 1, 0.5), 2.0)
	frame.draw_line(c - Vector2(0, 14), c + Vector2(0, 14), Color(1, 1, 1, 0.5), 2.0)
	if state == State.PLAY and int(Time.get_ticks_msec() / 500.0) % 2 == 0:
		frame.draw_circle(Vector2(30, s.y - 30), 8.0, Color(1, 0.15, 0.15))
		frame.draw_string(ThemeDB.fallback_font, Vector2(46, s.y - 23), "REC", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.8))
