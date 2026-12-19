extends Control
## ON THE CLOCK - game flow: title -> (brief -> viewfinder -> snap -> keep/retake) x N -> VIP review.
## The whole UI is built in code so the scene file stays tiny.

signal shutter_fired  ## Hook for sound/analytics. Drop a file at SHUTTER_SFX to hear it.

const SLOTS := 5  # one per photo spot
const START_TIME := 150.0
const RETAKE_PENALTY := 10.0
const LOW_TIME := 20.0
const BRIEF_TIME := 2.0
const AREA := Rect2(80, 80, 1120, 520)
const FIRST_TRY_BONUS := 5.0
const SfxGen := preload("res://scripts/sfx.gd")
## Sound hooks. Drop assets/sfx/<name>.wav (or .ogg/.mp3) to replace the built-in synth sounds.
const SFX_NAMES := ["shutter", "ding", "buzz", "squeak", "lock", "pop", "tick"]

enum State { TITLE, INTRO, HUB, TALK, BRIEF, PLAY, SNAP, RESULT, REVIEW }

const MapScript := preload("res://scripts/map.gd")
## game = index into MINIGAMES. Positions live at the top of scripts/map.gd (HOME_POS, ALLEY_POS, ...).
## "talk" = pre-shot banter: [speaker, line] pairs, 1-2 lines. "color" tints the speaker's portrait.
const SPOTS := [
	{"name": "ALLEY", "game": 3, "pos": MapScript.ALLEY_POS, "color": Color(0.55, 0.4, 0.7),   # Flash Charge (dim alley)
		"talk": [
			["Moody the Mime", "Ugh, it's SO dark back here. Don't flash me too early, I'm still brooding."],
			["Moody the Mime", "Wait until I'm glowing just right. Too much and I'm a ghost. Too little and I'm... also a ghost."],
		]},
	{"name": "WEDDING", "game": 0, "pos": MapScript.WEDDING_POS, "color": Color(0.95, 0.6, 0.7),  # Focus Wheel
		"talk": [
			["Bride Beatrice", "I can't stand still. Nerves! I pace closer, then farther, then closer."],
			["Bride Beatrice", "Catch me when I'm sharp and hold it! The veil has a mind of its own."],
		]},
	{"name": "PARK", "game": 1, "pos": MapScript.PARK_POS, "color": Color(0.45, 0.7, 0.5),     # Photobomb Dodge
		"talk": [
			["Dolores", "These pigeons think they're models. Coo-coo-CLICK, you know?"],
			["Dolores", "That tourist has said 'one more photo' for an hour. Be firm. Be quick. Don't scare the golden one."],
		]},
	{"name": "BAR", "game": 4, "pos": MapScript.BAR_POS, "color": Color(0.85, 0.45, 0.5),       # Pose Catch
		"talk": [
			["Rico the Bartender", "Tonight's special: the Shake & Pose! Everything's on the beat, friend."],
			["Rico the Bartender", "Watch for my wind-up, though. I fake people out. Sometimes I even fool... ah... AH-CHOO!"],
		]},
	{"name": "PARTY", "game": 2, "pos": MapScript.PARTY_POS, "color": Color(0.75, 0.55, 0.9),    # Blinking Curse
		"talk": [
			["Party Pam", "Everybody's been blinking for hours. It's the confetti. And the glitter. And the lights."],
			["Party Pam", "We squint right before we blink, promise! Say 'Smile!' and we'll try. Mostly."],
		]},
]
const INTRO_LINES := [
	"December 31st, 2026. The countdown to midnight has already begun.",
	"The biggest VIP client in town wants a finished portfolio. Tonight. Before the clock strikes twelve.",
	"Five photo spots on the island. Five slots in the binder. Shoot them in any order you like.",
	"Then run your photos to the STUDIO before the timer hits 00:00. Don't blow it.",
]

const MINIGAMES := [
	preload("res://scripts/focus_wheel.gd"),
	preload("res://scripts/photobomb.gd"),
	preload("res://scripts/blinking_curse.gd"),
	preload("res://scripts/flash_charge.gd"),
	preload("res://scripts/pose_catch.gd"),
]
const Q_NAMES := ["BAD", "OKAY", "PERFECT"]
const Q_COLORS := [Color(0.8, 0.15, 0.15), Color(0.75, 0.55, 0.0), Color(0.1, 0.6, 0.25)]
## Softer fills for the grade chip on the Polaroid (white text on top).
const Q_CHIP := [Color(0.88, 0.45, 0.5), Color(0.93, 0.68, 0.32), Color(0.4, 0.74, 0.55)]

var state := State.TITLE
var time_left := START_TIME
var brief_left := 0.0
var photos: Array = []      # each: {tex: ImageTexture, q: int, label: String}
var pending: Dictionary = {}
var retakes := 0
var spot_done: Array = []
var delivered := false          # the portfolio reached the STUDIO
var cur_spot := 0
var intro_idx := 0
var intro_tween: Tween
var hub: SubViewportContainer   # shows the walkable map without the camera moving the HUD
var map                         # map.gd instance living inside the SubViewport
var intro_screen: Control
var intro_label: Label
var minigames: Array = []
var current = null          # active minigame node (untyped: scripts add their own methods)

# UI nodes
var world: Control
var frame: Control
const HUD_BG := Color(1.0, 0.98, 1.0, 0.95)
const HUD_INK := Color(0.33, 0.2, 0.46)
const HUD_INK_SOFT := Color(0.45, 0.36, 0.56)
const SLOT_EMPTY := Color(0.93, 0.89, 0.98, 0.92)
const SLOT_NUM := Color(0.6, 0.52, 0.7)

var clock_label: Label
var clock_pill: Panel
var clock_style: StyleBoxFlat
var hint_pill: Panel
var info_pill: Panel
var slot_styles: Array = []
var slot_nums: Array = []
var res_chip_style: StyleBoxFlat
var _hint_cache := "\u0001"
var _info_cache := "\u0001"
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
var res_bonus: Label
var flash: ColorRect
var sfx_players := {}
var attempts := 0   # retakes used at the current spot
var score := 0
var talk_panel: Control
var talk_portrait: Control
var talk_name: Label
var talk_text: Label
var talk_prompt: Label
var talk_pause: Label
var talk_lines: Array = []
var talk_idx := 0
var talk_tween: Tween
var title_screen: Control
var title_glow: Panel
var title_busy := false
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
	# The root Control would otherwise swallow every mouse click before the minigames see it.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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


## Soft rounded box with an optional gentle shadow. The one look used by every HUD piece and card.
func _style(bg: Color, radius: int = 14, shadow: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if shadow > 0:
		s.shadow_color = Color(0.4, 0.25, 0.55, 0.3)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, shadow * 0.35)
	return s


func _panel(pos: Vector2, sz: Vector2, style: StyleBoxFlat) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = pos
	p.size = sz
	return p


## Rounded pastel button: dark text on a light fill, lighter on hover, a touch darker when pressed.
func _soft_button(text: String, pos: Vector2, sz: Vector2, px: int, bg: Color, ink: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE  # so Space can never "press" a button
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", px)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, ink)
	b.add_theme_stylebox_override("normal", _style(bg, 24, 10))
	b.add_theme_stylebox_override("hover", _style(bg.lightened(0.2), 24, 14))
	b.add_theme_stylebox_override("pressed", _style(bg.darkened(0.1), 24, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


## Resizes a pill to hug its label (shrinking the font for very long text) and hides it when empty.
func _fit_pill(pill: Panel, label: Label, px: int, pad: float) -> void:
	var text := label.text
	pill.visible = text != ""
	if text == "":
		return
	var font := ThemeDB.fallback_font
	var s := px
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	while w > 1180.0 and s > 14:
		s -= 2
		w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	label.add_theme_font_size_override("font_size", s)
	var pw := w + pad
	pill.size.x = pw
	pill.position.x = (1280.0 - pw) * 0.5
	label.size = Vector2(pw, pill.size.y)


func _sync_bars() -> void:
	if hint_label.text != _hint_cache:
		_hint_cache = hint_label.text
		_fit_pill(hint_pill, hint_label, 24, 48.0)
	if info_label.text != _info_cache:
		_info_cache = info_label.text
		_fit_pill(info_pill, info_label, 18, 36.0)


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

	hub = SubViewportContainer.new()
	hub.stretch = true
	hub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hub.position = Vector2.ZERO
	hub.size = Vector2(1280, 720)
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.handle_input_locally = false
	hub.add_child(sv)
	map = MapScript.new()
	sv.add_child(map)
	map.setup(SPOTS)
	hub.visible = false
	world.add_child(hub)

	for s in MINIGAMES:
		var m
		# Flash Charge lives in main.tscn as a node, so its tuning shows up in the Inspector.
		var scene_node := get_node_or_null("FlashCharge") if s.resource_path.ends_with("flash_charge.gd") else null
		if scene_node:
			m = scene_node
			remove_child(m)
		else:
			m = s.new()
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

	# HUD, one soft pastel look everywhere: clock pill (top-left), Polaroid tray (top-right),
	# controls pill + status pill (bottom). All of it sits outside the photo area.
	clock_style = _style(HUD_BG, 30, 9)
	clock_pill = _panel(Vector2(24, 10), Vector2(176, 60), clock_style)
	clock_pill.pivot_offset = Vector2(88, 30)
	world.add_child(clock_pill)
	clock_label = _label("2:30", 40, HUD_INK, HORIZONTAL_ALIGNMENT_CENTER)
	clock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_at(clock_label, Vector2.ZERO, Vector2(176, 60))
	clock_pill.add_child(clock_label)

	# Small Polaroid slots, no tray behind them: each one carries its own soft shadow.
	const SLOT_W := 40.0
	const SLOT_H := 42.0
	const SLOT_GAP := 6.0
	var slots_w := SLOTS * SLOT_W + (SLOTS - 1) * SLOT_GAP
	for i in SLOTS:
		var st := _style(SLOT_EMPTY, 8, 7)
		var f := _panel(Vector2(1280.0 - 28.0 - slots_w + i * (SLOT_W + SLOT_GAP), 16), Vector2(SLOT_W, SLOT_H), st)
		f.add_child(_panel(Vector2(3, 3), Vector2(SLOT_W - 6, 20), _style(Color(0.86, 0.81, 0.93), 4, 0)))
		var t := TextureRect.new()
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.clip_contents = true
		_at(t, Vector2(3, 3), Vector2(SLOT_W - 6, 20))
		f.add_child(t)
		var n := _label(str(i + 1), 14, SLOT_NUM, HORIZONTAL_ALIGNMENT_CENTER)
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_at(n, Vector2(0, 24), Vector2(SLOT_W, 16))
		f.add_child(n)
		world.add_child(f)
		slot_frames.append(f)
		slot_styles.append(st)
		slot_tex.append(t)
		slot_nums.append(n)

	hint_label = _label("", 24, HUD_INK, HORIZONTAL_ALIGNMENT_CENTER)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_pill = _panel(Vector2(0, 610), Vector2(100, 42), _style(HUD_BG, 21, 8))
	hint_pill.add_child(hint_label)
	hint_pill.visible = false
	world.add_child(hint_pill)
	info_label = _label("", 18, HUD_INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	info_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	info_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info_pill = _panel(Vector2(0, 662), Vector2(100, 32), _style(HUD_BG, 16, 6))
	info_pill.add_child(info_label)
	info_pill.visible = false
	world.add_child(info_pill)

	_build_brief_card()
	_build_talk_panel()
	_build_result_panel()

	flash = _rect(Vector2.ZERO, Vector2(1280, 720), Color(1, 1, 1, 0))
	add_child(flash)

	_setup_sfx()
	for m in minigames:
		m.sfx.connect(_play_sfx)
		m.snap_requested.connect(_on_snap_requested)

	_build_review_screen()
	_build_intro_screen()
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
	# a light lavender wash instead of a dark box: the dimmed map/scene stays readable behind the cards
	result_panel.add_child(_panel(Vector2.ZERO, AREA.size, _style(Color(0.95, 0.91, 1.0, 0.95), 0, 0)))

	# Polaroid card, soft shadow, slight tilt
	polaroid = _plain_control(Vector2(70, 40), Vector2(440, 440))
	polaroid.pivot_offset = Vector2(220, 220)
	polaroid.add_child(_panel(Vector2.ZERO, Vector2(440, 440), _style(Color(1.0, 0.995, 0.98), 16, 22)))
	polaroid.add_child(_panel(Vector2(18, 18), Vector2(404, 208), _style(Color(0.93, 0.9, 0.96), 8, 0)))   # photo well
	res_photo = TextureRect.new()
	res_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	res_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	res_photo.clip_contents = true
	_at(res_photo, Vector2(18, 18), Vector2(404, 208))
	polaroid.add_child(res_photo)
	res_caption = _label("", 34, Color(0.28, 0.18, 0.4), HORIZONTAL_ALIGNMENT_CENTER)
	res_caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	_at(res_caption, Vector2(10, 240), Vector2(420, 48))
	polaroid.add_child(res_caption)
	# grade as a rounded colored chip
	res_chip_style = _style(Color(0.6, 0.8, 0.6), 18, 0)
	var chip := _panel(Vector2(110, 300), Vector2(220, 40), res_chip_style)
	polaroid.add_child(chip)
	res_quality = _label("", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	res_quality.autowrap_mode = TextServer.AUTOWRAP_OFF
	res_quality.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_at(res_quality, Vector2(0, 0), Vector2(220, 40))
	chip.add_child(res_quality)
	res_bonus = _label("", 20, Color(0.55, 0.38, 0.08), HORIZONTAL_ALIGNMENT_CENTER)
	res_bonus.autowrap_mode = TextServer.AUTOWRAP_OFF
	_at(res_bonus, Vector2(10, 350), Vector2(420, 28))
	polaroid.add_child(res_bonus)
	res_slot = _label("", 18, Color(0.55, 0.48, 0.65), HORIZONTAL_ALIGNMENT_CENTER)
	_at(res_slot, Vector2(10, 392), Vector2(420, 28))
	polaroid.add_child(res_slot)
	polaroid.rotation = -0.035
	result_panel.add_child(polaroid)

	# action cards
	result_panel.add_child(_soft_button("KEEP   (K)", Vector2(590, 100), Vector2(420, 104), 34, Color(0.72, 0.93, 0.8), Color(0.12, 0.38, 0.24), _keep))
	result_panel.add_child(_soft_button("RETAKE   (R)    -%ds" % int(RETAKE_PENALTY), Vector2(590, 232), Vector2(420, 104), 30, Color(1.0, 0.82, 0.82), Color(0.55, 0.18, 0.2), _retake))
	var note_card := _panel(Vector2(590, 366), Vector2(420, 78), _style(Color(1, 1, 1, 0.9), 16, 8))
	var note := _label("Retake discards this shot and burns %d seconds. The clock keeps running!" % int(RETAKE_PENALTY),
		18, HUD_INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_at(note, Vector2(16, 0), Vector2(388, 78))
	note_card.add_child(note)
	result_panel.add_child(note_card)
	result_panel.visible = false
	world.add_child(result_panel)


## START button position on the artwork, in the game's 1280x720 space.
## The art is 1920x1080 (same 16:9 shape), so these are its pixel rect x 2/3.
const START_HITBOX := Rect2(543, 492, 194, 71)
const TITLE_ART := "res://assets/onelastshot.png"


func _load_title_art() -> Texture2D:
	if ResourceLoader.exists(TITLE_ART):
		return load(TITLE_ART)
	# Not imported yet (e.g. first run before the editor scanned the file): read the PNG directly.
	var img := Image.load_from_file(ProjectSettings.globalize_path(TITLE_ART))
	if img:
		return ImageTexture.create_from_image(img)
	push_warning("Title art not found at %s" % TITLE_ART)
	return null


func _build_title_screen() -> void:
	title_screen = Control.new()
	title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var art := TextureRect.new()
	art.texture = _load_title_art()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks must not fall through to the hidden game
	title_screen.add_child(art)

	# soft highlight that fades in over the drawn START button on hover
	title_glow = Panel.new()
	var glow_style := StyleBoxFlat.new()
	glow_style.bg_color = Color(1, 1, 1, 0.28)
	glow_style.set_corner_radius_all(14)
	title_glow.add_theme_stylebox_override("panel", glow_style)
	title_glow.position = START_HITBOX.position
	title_glow.size = START_HITBOX.size
	title_glow.pivot_offset = START_HITBOX.size * 0.5
	title_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_glow.modulate.a = 0.0
	title_screen.add_child(title_glow)

	# invisible hitbox over the START button in the artwork
	var hit := Button.new()
	hit.position = START_HITBOX.position
	hit.size = START_HITBOX.size
	hit.focus_mode = Control.FOCUS_NONE  # Space/Enter are handled in _unhandled_input
	hit.flat = true
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for sb in ["normal", "hover", "pressed", "focus", "disabled"]:
		hit.add_theme_stylebox_override(sb, empty)
	hit.mouse_entered.connect(_title_hover.bind(true))
	hit.mouse_exited.connect(_title_hover.bind(false))
	hit.pressed.connect(_title_start)
	title_screen.add_child(hit)
	add_child(title_screen)


func _title_hover(on: bool) -> void:
	if title_busy:
		return
	if on:
		_play_sfx("tick")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(title_glow, "modulate:a", 1.0 if on else 0.0, 0.12)
	tw.tween_property(title_glow, "scale", Vector2.ONE * (1.06 if on else 1.0), 0.12)


## Click / Space / Enter: shutter click + white flash, then the normal intro.
func _title_start() -> void:
	if title_busy or state != State.TITLE:
		return
	title_busy = true
	title_glow.modulate.a = 1.0
	_play_shutter()
	_do_flash()
	await get_tree().create_timer(0.3).timeout
	if state != State.TITLE:
		return
	title_busy = false
	_start_intro()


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
	review_buttons.add_child(_button("PLAY AGAIN", Vector2(0, 0), Vector2(320, 64), 28, _start_game))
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
	talk_panel.visible = false
	result_panel.visible = false
	review_screen.visible = false
	map.set_active(false)
	hub.visible = false
	intro_screen.visible = false
	title_screen.visible = true
	title_busy = false
	title_glow.modulate.a = 0.0
	title_glow.scale = Vector2.ONE
	time_left = START_TIME
	photos.clear()
	_update_slots()
	_update_clock()


func _start_intro() -> void:
	state = State.INTRO
	title_screen.visible = false
	review_screen.visible = false
	intro_screen.visible = true
	intro_idx = -1
	_next_intro()


func _next_intro() -> void:
	intro_idx += 1
	if intro_idx >= INTRO_LINES.size():
		intro_screen.visible = false
		_start_game()
		return
	intro_label.text = INTRO_LINES[intro_idx]
	intro_label.visible_ratio = 0.0
	if intro_tween:
		intro_tween.kill()
	intro_tween = create_tween()
	intro_tween.tween_property(intro_label, "visible_ratio", 1.0, 1.4)


func _intro_advance() -> void:
	if intro_label.visible_ratio < 1.0:
		if intro_tween:
			intro_tween.kill()
		intro_label.visible_ratio = 1.0
	else:
		_next_intro()


func _build_intro_screen() -> void:
	intro_screen = _plain_control(Vector2.ZERO, Vector2(1280, 720))
	var bg := _rect(Vector2.ZERO, Vector2(1280, 720), Color(0.05, 0.05, 0.1))
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_screen.add_child(bg)
	var big := _label("11:59 PM", 90, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
	_at(big, Vector2(0, 160), Vector2(1280, 110))
	intro_screen.add_child(big)
	var box := _rect(Vector2(140, 440), Vector2(1000, 190), Color(0.96, 0.94, 0.88))
	intro_screen.add_child(box)
	var who := _label("YOU", 22, Color(0.5, 0.3, 0.1))
	_at(who, Vector2(24, 12), Vector2(200, 30))
	box.add_child(who)
	intro_label = _label("", 32, Color(0.1, 0.1, 0.15))
	_at(intro_label, Vector2(24, 50), Vector2(952, 120))
	box.add_child(intro_label)
	var tip := _label("Click / Space to continue   -   Esc to skip", 20, Color(0.6, 0.6, 0.65), HORIZONTAL_ALIGNMENT_CENTER)
	_at(tip, Vector2(0, 650), Vector2(1280, 30))
	intro_screen.add_child(tip)
	intro_screen.visible = false
	add_child(intro_screen)


func _start_game() -> void:
	title_screen.visible = false
	review_screen.visible = false
	intro_screen.visible = false
	time_left = START_TIME
	photos.clear()
	retakes = 0
	score = 0
	attempts = 0
	delivered = false
	spot_done = []
	spot_done.resize(SPOTS.size())
	spot_done.fill(false)
	map.reset()
	_update_slots()
	_enter_hub()


func _enter_hub() -> void:
	for m in minigames:
		m.freeze()
		m.visible = false
	result_panel.visible = false
	brief_card.visible = false
	hub.visible = true
	map.set_active(true)
	info_label.text = _info_text()
	state = State.HUB


func _nearest_spot() -> int:
	return map.nearest_spot()


func _update_hub(_delta: float) -> void:
	var n: int = map.nearest_spot()
	if n >= 0:
		hint_label.text = "Press E to photograph: %s" % SPOTS[n].name
	elif map.can_deliver():
		hint_label.text = "Press E to deliver your portfolio to the STUDIO!"
	elif map.delivering:
		hint_label.text = "All %d photos kept!  Run to the STUDIO (bottom-left) and deliver them!" % SLOTS
	else:
		hint_label.text = "WASD / Arrows: walk   ·   Shift: sprint   ·   %d of %d photos kept - go to any spot you like" % [photos.size(), SLOTS]


func _begin_shot(spot: int) -> void:
	cur_spot = spot
	current = minigames[SPOTS[spot].game]
	current.begin_spot()
	attempts = 0
	for m in minigames:
		m.freeze()
		m.visible = false
	map.set_active(false)
	result_panel.visible = false
	_start_talk(spot)


# ------------------------------------------------------------------ pre-shot banter (clock is PAUSED)

func _build_talk_panel() -> void:
	talk_panel = _plain_control(Vector2.ZERO, Vector2(1280, 720))
	talk_panel.add_child(_rect(AREA.position, AREA.size, Color(0.1, 0.05, 0.15, 0.38)))
	var box := _rect(Vector2(150, 395), Vector2(980, 190), Color(1.0, 0.98, 0.95, 0.97))
	talk_panel.add_child(box)
	talk_portrait = _plain_control(Vector2(18, 18), Vector2(130, 154))
	talk_portrait.clip_contents = true   # the shoulders must not spill out of the box
	talk_portrait.draw.connect(_draw_portrait)
	box.add_child(talk_portrait)
	talk_name = _label("", 26, Color(0.55, 0.3, 0.65))
	_at(talk_name, Vector2(168, 12), Vector2(790, 36))
	box.add_child(talk_name)
	talk_text = _label("", 30, Color(0.18, 0.12, 0.22))
	_at(talk_text, Vector2(168, 52), Vector2(790, 100))
	box.add_child(talk_text)
	talk_prompt = _label("Space / Click: next      Esc: skip", 18, Color(0.55, 0.5, 0.6), HORIZONTAL_ALIGNMENT_RIGHT)
	_at(talk_prompt, Vector2(560, 154), Vector2(400, 28))
	box.add_child(talk_prompt)
	talk_pause = _label("CLOCK PAUSED", 22, Color(1.0, 0.9, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	talk_pause.add_theme_constant_override("outline_size", 6)
	talk_pause.add_theme_color_override("font_outline_color", Color(0.3, 0.15, 0.4, 0.8))
	_at(talk_pause, Vector2(20, 74), Vector2(300, 30))
	talk_panel.add_child(talk_pause)
	talk_panel.visible = false
	world.add_child(talk_panel)


func _draw_portrait() -> void:
	var col: Color = SPOTS[cur_spot].color
	var tm := Time.get_ticks_msec() / 1000.0
	var yo := sin(tm * 6.0) * 1.5 if talk_text.visible_ratio < 1.0 else 0.0   # bobs while talking
	var c := Vector2(65, 84 + yo)
	talk_portrait.draw_circle(Vector2(65, 150), 78.0, Color(col.r, col.g, col.b, 0.9))
	talk_portrait.draw_circle(c, 44.0, Color(0.95, 0.8, 0.68))
	talk_portrait.draw_circle(c + Vector2(-16, -2), 5.0, Color(0.25, 0.15, 0.25))
	talk_portrait.draw_circle(c + Vector2(16, -2), 5.0, Color(0.25, 0.15, 0.25))
	var open := talk_text.visible_ratio < 1.0 and int(tm * 10.0) % 2 == 0
	if open:
		talk_portrait.draw_circle(c + Vector2(0, 22), 7.0, Color(0.55, 0.25, 0.3))
	else:
		talk_portrait.draw_arc(c + Vector2(0, 14), 14.0, 0.3, PI - 0.3, 10, Color(0.55, 0.25, 0.3), 3.0)
	talk_portrait.draw_circle(c + Vector2(-27, 12), 6.0, Color(1.0, 0.65, 0.7, 0.45))
	talk_portrait.draw_circle(c + Vector2(27, 12), 6.0, Color(1.0, 0.65, 0.7, 0.45))
	talk_portrait.draw_arc(c + Vector2(0, -8), 44.0, PI * 1.08, PI * 1.92, 16, col.darkened(0.25), 12.0)


func _start_talk(spot: int) -> void:
	talk_lines = SPOTS[spot].talk
	talk_idx = -1
	talk_panel.visible = true
	hint_label.text = ""
	info_label.text = _info_text()
	state = State.TALK
	_next_talk()


func _next_talk() -> void:
	talk_idx += 1
	if talk_idx >= talk_lines.size():
		_end_talk()
		return
	var line: Array = talk_lines[talk_idx]
	talk_name.text = String(line[0]).to_upper()
	talk_text.text = line[1]
	talk_text.visible_ratio = 0.0
	talk_prompt.text = ("Space / Click: next" if talk_idx < talk_lines.size() - 1 else "Space / Click: take the shot") + "      Esc: skip"
	if talk_tween:
		talk_tween.kill()
	talk_tween = create_tween()
	talk_tween.tween_property(talk_text, "visible_ratio", 1.0, maxf(0.5, float(String(line[1]).length()) * 0.025))
	_play_sfx("tick")


func _advance_talk() -> void:
	if talk_text.visible_ratio < 1.0:
		if talk_tween:
			talk_tween.kill()
		talk_text.visible_ratio = 1.0   # first press completes the line
	else:
		_next_talk()


func _end_talk() -> void:
	if talk_tween:
		talk_tween.kill()
	talk_panel.visible = false
	_begin_brief()


func _begin_brief() -> void:
	hub.visible = false
	brief_shot.text = "%s  -  SHOT %d OF %d" % [SPOTS[cur_spot].name.to_upper(), photos.size() + 1, SLOTS]
	brief_title.text = current.title
	brief_text.text = current.brief
	brief_card.visible = true
	hint_label.text = ""
	info_label.text = _info_text()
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
	if state in [State.HUB, State.BRIEF, State.PLAY, State.SNAP, State.RESULT]:
		time_left -= delta
		if time_left <= 0.0:
			time_left = 0.0
			_update_clock()
			_end_game()
			return
		if state == State.HUB:
			_update_hub(delta)
		if state == State.BRIEF:
			brief_left -= delta
			if brief_left <= 0.0:
				_begin_play()
	_update_clock()
	_sync_bars()
	frame.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if state == State.TITLE:
		if event is InputEventKey and event.pressed and not event.echo \
				and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
			_title_start()
	elif state == State.INTRO:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				if intro_tween:
					intro_tween.kill()
				intro_screen.visible = false
				_start_game()
			elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_E:
				_intro_advance()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_intro_advance()
	elif state == State.TALK:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				_end_talk()
			elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				_advance_talk()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_advance_talk()
	elif state == State.HUB:
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_E or event.keycode == KEY_SPACE):
			var n := _nearest_spot()
			if n >= 0:
				_begin_shot(n)
			elif map.can_deliver():
				delivered = true
				_play_sfx("ding")
				_end_game()
	elif state == State.PLAY:
		var snap := false
		if current.custom_snap:
			pass  # hold-and-release minigames emit snap_requested themselves
		elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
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


func _on_snap_requested() -> void:
	if state == State.PLAY:
		_snap()


func _snap() -> void:
	state = State.SNAP
	var q: int = current.evaluate()
	current.freeze()
	hint_label.text = ""
	_play_shutter()
	# Strip every bit of UI from the picture: the minigame's own meters/labels, the viewfinder
	# brackets, and any floating "+5s!" text that drifted into the frame. Restored right after.
	current.set_photo_mode(true)
	frame.visible = false
	var floats := get_tree().get_nodes_in_group("float_text")
	for f in floats:
		f.visible = false
	await RenderingServer.frame_post_draw
	if state != State.SNAP:
		current.set_photo_mode(false)
		frame.visible = true
		return
	var img := get_viewport().get_texture().get_image()
	current.set_photo_mode(false)
	frame.visible = true
	for f in floats:
		if is_instance_valid(f):
			f.visible = true
	var sc := Vector2(img.get_size()) / get_viewport_rect().size
	var region := Rect2i(Vector2i(AREA.position * sc), Vector2i(AREA.size * sc))
	var tex := ImageTexture.create_from_image(img.get_region(region))
	pending = {"tex": tex, "q": q, "label": current.label_for(q),
		"bonus_time": current.bonus_time, "bonus_text": current.bonus_text, "score_bonus": current.score_bonus}
	_do_flash()
	_do_shake()
	_play_sfx("ding" if q == 2 else ("buzz" if q == 0 else "lock"))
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
	res_chip_style.bg_color = Q_CHIP[q]
	# what Keep will earn, spelled out on its own line (same amounts _keep() applies)
	var parts: Array = []
	if q == 2 or attempts == 0:
		parts.append("+%ds first-try / perfect" % int(FIRST_TRY_BONUS))
	if pending.bonus_time > 0.0:
		parts.append("+%ds %s" % [int(pending.bonus_time), String(pending.bonus_text).capitalize()])
	res_bonus.text = "   ·   ".join(parts) if parts.size() > 0 else "No time bonus on this one"
	res_slot.text = "Portfolio slot %d of %d" % [photos.size() + 1, SLOTS]
	result_panel.visible = true
	hint_label.text = "K / Enter: Keep      R: Retake (-%ds)" % int(RETAKE_PENALTY)
	polaroid.scale = Vector2(0.6, 0.6)
	create_tween().tween_property(polaroid, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _keep() -> void:
	if state != State.RESULT:
		return
	photos.append(pending)
	spot_done[cur_spot] = true
	map.set_done(cur_spot)
	# time bonuses: a Perfect shot, or any shot kept on the first try, gives +5s (no stacking)
	var gain := 0.0
	if pending.q == 2 or attempts == 0:
		gain += FIRST_TRY_BONUS
		_float_text("+%ds!" % int(FIRST_TRY_BONUS), Color(0.4, 1.0, 0.5), 0)
	if pending.bonus_time > 0.0:
		gain += pending.bonus_time
		_float_text("%s +%ds" % [pending.bonus_text, int(pending.bonus_time)], Color(1, 0.85, 0.2), 1)
	time_left += gain
	score += [0, 50, 100][pending.q] + pending.score_bonus
	_update_slots()
	if photos.size() >= SLOTS:
		_float_text("ALL PHOTOS KEPT!  To the STUDIO!", Color(1.0, 0.85, 0.3), 2)
	_enter_hub()  # after the last photo the map switches to "deliver to the STUDIO" mode


func _retake() -> void:
	if state != State.RESULT:
		return
	retakes += 1
	attempts += 1
	time_left -= RETAKE_PENALTY
	_float_text("-%ds" % int(RETAKE_PENALTY), Color(1, 0.3, 0.3), 0)
	info_label.text = _info_text()
	_begin_play()  # straight back to the same minigame; the clock never stopped


func _end_game() -> void:
	if state == State.REVIEW:
		return
	state = State.REVIEW
	for m in minigames:
		m.freeze()
	brief_card.visible = false
	result_panel.visible = false
	map.set_active(false)
	hub.visible = false
	hint_label.text = ""
	_run_review()


# ------------------------------------------------------------------ review

func _ending_id() -> String:
	if photos.size() < SLOTS or not delivered:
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
				"text": ("Midnight strikes. The photos never made it to the studio. The VIP walks out." if photos.size() >= SLOTS
					else "Midnight strikes. The VIP walks out with %d of %d slots filled." % [photos.size(), SLOTS])}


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

func _info_text() -> String:
	return "Retakes: %d     Score: %d" % [retakes, score]


func _setup_sfx() -> void:
	for n in SFX_NAMES:
		var p := AudioStreamPlayer.new()
		var stream: AudioStream = null
		for ext in ["wav", "ogg", "mp3"]:
			var path := "res://assets/sfx/%s.%s" % [n, ext]
			if ResourceLoader.exists(path):
				stream = load(path)
				break
		p.stream = stream if stream else SfxGen.make(n)
		add_child(p)
		sfx_players[n] = p


func _play_sfx(n: String) -> void:
	if sfx_players.has(n):
		sfx_players[n].play()


func _play_shutter() -> void:
	shutter_fired.emit()
	_play_sfx("shutter")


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


## Floating "+5s!" / "-10s" popups: a soft rounded chip whose tint follows the message
## (green = good, red = penalty, gold = bonus). Dark readable text, no outlines.
func _float_text(text: String, color: Color = Color(1, 0.3, 0.3), row: int = 0) -> void:
	var tint := color.lerp(Color.WHITE, 0.72)
	var ink := color.darkened(0.55)
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 40.0
	var chip := _panel(Vector2(24, 80.0 + row * 50.0), Vector2(w, 42), _style(Color(tint.r, tint.g, tint.b, 0.97), 21, 8))
	chip.add_to_group("float_text")
	var l := _label(text, 28, ink, HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_at(l, Vector2.ZERO, chip.size)
	chip.add_child(l)
	add_child(chip)
	var y := chip.position.y
	var tw := create_tween().set_parallel(true)
	tw.tween_property(chip, "position:y", y + 36.0, 1.8)
	tw.tween_property(chip, "modulate:a", 0.0, 1.0).set_delay(1.0)
	tw.chain().tween_callback(chip.queue_free)


func _update_clock() -> void:
	var secs := int(ceil(time_left))
	clock_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	var live: bool = state != State.TITLE and state != State.REVIEW and state != State.TALK
	if state == State.TALK:
		clock_label.add_theme_color_override("font_color", Color(0.3, 0.5, 0.85))   # frozen / paused
		clock_style.bg_color = Color(0.88, 0.94, 1.0, 0.97)
		clock_pill.scale = Vector2.ONE
	elif live and time_left <= LOW_TIME:
		var rate := 2.0 if time_left > 8.0 else 4.0
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * rate)
		clock_label.add_theme_color_override("font_color", Color(0.85, 0.2, 0.3))
		clock_style.bg_color = Color(1.0, 0.9, 0.92).lerp(Color(1.0, 0.76, 0.8), pulse)
		clock_pill.scale = Vector2.ONE * (1.0 + 0.07 * pulse)
	else:
		clock_label.add_theme_color_override("font_color", HUD_INK)
		clock_style.bg_color = HUD_BG
		clock_pill.scale = Vector2.ONE


func _update_slots() -> void:
	for i in SLOTS:
		var f: Panel = slot_frames[i]
		var t: TextureRect = slot_tex[i]
		var st: StyleBoxFlat = slot_styles[i]
		if i < photos.size():
			st.bg_color = Color(1.0, 0.99, 0.96)
			t.texture = photos[i].tex
			slot_nums[i].text = "✓"
			slot_nums[i].add_theme_color_override("font_color", Color(0.3, 0.7, 0.5))
		else:
			st.bg_color = SLOT_EMPTY
			t.texture = null
			slot_nums[i].text = str(i + 1)
			slot_nums[i].add_theme_color_override("font_color", SLOT_NUM)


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
