extends Control
## The pre-shot "mission folder" card: full-screen art (assets/card.png) with the minigame name + description
## on the folder's white label and the spot's Tips & Tricks on the paper-clipped sticky note.
##
## FINE-TUNING: every position / size / rotation / font below is an @export. Select the `BriefCard` node in
## scenes/main.tscn to edit them in the Inspector, or change the defaults here. All coordinates are in the
## game's 1280x720 space (card.png is 1920x1080, so an image pixel x 2/3 = a game pixel).
## The TEXT itself comes from each minigame (title, brief, tips) and from SPOTS in main.gd (the spot name).

const SCREEN := Vector2(1280, 720)

@export_group("Background")
@export_file("*.png") var art_path := "res://assets/card.png"

@export_group("Folder label (white box)")
## Centre of the white label on the art.
@export var label_center := Vector2(498, 341)
## Size of the writable area inside the white label.
@export var label_size := Vector2(404, 152)
## The folder is slightly tilted; negative = rises to the right.
@export_range(-15.0, 15.0, 0.1) var label_rotation_deg := -2.4
@export var label_padding := Vector2(14, 6)
## Largest font sizes; text shrinks automatically if it would overflow the box.
@export var label_spot_font := 16
@export var label_title_font := 34
@export var label_desc_font := 21
@export var label_spot_color := Color(0.8, 0.5, 0.62)
@export var label_title_color := Color(0.6, 0.28, 0.45)
@export var label_desc_color := Color(0.36, 0.26, 0.22)

@export_group("Sticky note")
@export var note_center := Vector2(935, 372)
@export var note_size := Vector2(350, 270)
## The note is tilted the other way; positive = clockwise.
@export_range(-15.0, 15.0, 0.1) var note_rotation_deg := 3.5
@export var note_header := "TIPS & TRICKS"
@export var note_header_font := 26
@export var note_tip_font := 22
@export var note_header_color := Color(0.62, 0.4, 0.3)
@export var note_ink := Color(0.33, 0.24, 0.18)
@export var note_bullet_color := Color(0.88, 0.5, 0.6)

var _art: TextureRect
var _label_box: Control
var _note_box: Control
var _pause_pill: Panel


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_ensure_art()


func _load_art() -> Texture2D:
	if ResourceLoader.exists(art_path):
		return load(art_path)
	var img := Image.load_from_file(ProjectSettings.globalize_path(art_path))
	if img:
		return ImageTexture.create_from_image(img)
	push_warning("Card art not found at %s" % art_path)
	return null


func _ensure_art() -> void:
	if _art:
		return
	_art = TextureRect.new()
	_art.texture = _load_art()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.position = Vector2.ZERO
	_art.size = SCREEN
	add_child(_art)
	move_child(_art, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.88, 0.94, 1.0, 0.97)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.4, 0.25, 0.55, 0.3)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	_pause_pill = Panel.new()
	_pause_pill.add_theme_stylebox_override("panel", sb)
	_pause_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_pill.position = Vector2(24, 76)
	_pause_pill.size = Vector2(176, 28)
	var l := _mk_label("CLOCK PAUSED", 16, Color(0.3, 0.5, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2.ZERO
	l.size = _pause_pill.size
	_pause_pill.add_child(l)
	add_child(_pause_pill)


func _mk_label(text: String, px: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A tilted container whose local (0,0) is the top-left of the writable area.
func _tilted(center: Vector2, sz: Vector2, deg: float) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size = sz
	c.position = center - sz * 0.5
	c.pivot_offset = sz * 0.5
	c.rotation = deg_to_rad(deg)
	return c


func _fit_line(text: String, max_px: int, width: float) -> int:
	var f := ThemeDB.fallback_font
	var s := max_px
	while s > 10 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > width:
		s -= 1
	return s


func _fit_wrapped(text: String, max_px: int, width: float, max_h: float) -> int:
	var f := ThemeDB.fallback_font
	var s := max_px
	while s > 10 and f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, s).y * 1.12 > max_h:
		s -= 1
	return s


func show_card(spot: String, shot: int, total: int, title: String, desc: String, tips: Array, paused: bool = true) -> void:
	_ensure_art()
	_pause_pill.visible = paused
	_build_label(spot, shot, total, title, desc)
	_build_note(tips)
	visible = true


func hide_card() -> void:
	visible = false


func _build_label(spot: String, shot: int, total: int, title: String, desc: String) -> void:
	if _label_box:
		_label_box.queue_free()
	_label_box = _tilted(label_center, label_size, label_rotation_deg)
	add_child(_label_box)
	var inner_w := label_size.x - label_padding.x * 2.0
	var f := ThemeDB.fallback_font
	var spot_text := "%s  -  SHOT %d OF %d" % [spot.to_upper(), shot, total]
	var spot_px := _fit_line(spot_text, label_spot_font, inner_w)
	var title_px := _fit_line(title, label_title_font, inner_w)
	var spot_h := f.get_height(spot_px)
	var title_h := f.get_height(title_px)
	var desc_max_h := label_size.y - label_padding.y * 2.0 - spot_h - title_h - 6.0
	var desc_px := _fit_wrapped(desc, label_desc_font, inner_w, desc_max_h)
	var desc_h := f.get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_CENTER, inner_w, desc_px).y * 1.1
	var y := maxf(label_padding.y, (label_size.y - (spot_h + 2.0 + title_h + 4.0 + desc_h)) * 0.5)
	var l1 := _mk_label(spot_text, spot_px, label_spot_color, HORIZONTAL_ALIGNMENT_CENTER)
	l1.autowrap_mode = TextServer.AUTOWRAP_OFF
	l1.position = Vector2(label_padding.x, y)
	l1.size = Vector2(inner_w, spot_h)
	_label_box.add_child(l1)
	y += spot_h + 2.0
	var l2 := _mk_label(title, title_px, label_title_color, HORIZONTAL_ALIGNMENT_CENTER)
	l2.autowrap_mode = TextServer.AUTOWRAP_OFF
	l2.position = Vector2(label_padding.x, y)
	l2.size = Vector2(inner_w, title_h)
	_label_box.add_child(l2)
	y += title_h + 4.0
	var l3 := _mk_label(desc, desc_px, label_desc_color, HORIZONTAL_ALIGNMENT_CENTER)
	l3.position = Vector2(label_padding.x, y)
	l3.size = Vector2(inner_w, desc_h)
	_label_box.add_child(l3)


func _build_note(tips: Array) -> void:
	if _note_box:
		_note_box.queue_free()
	_note_box = _tilted(note_center, note_size, note_rotation_deg)
	add_child(_note_box)
	var f := ThemeDB.fallback_font
	var head_h := f.get_height(note_header_font)
	var head := _mk_label(note_header, note_header_font, note_header_color, HORIZONTAL_ALIGNMENT_CENTER)
	head.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.position = Vector2(0, 0)
	head.size = Vector2(note_size.x, head_h)
	_note_box.add_child(head)
	var rule := ColorRect.new()
	rule.color = Color(note_header_color.r, note_header_color.g, note_header_color.b, 0.35)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.position = Vector2(note_size.x * 0.2, head_h + 4.0)
	rule.size = Vector2(note_size.x * 0.6, 2.0)
	_note_box.add_child(rule)
	var top := head_h + 16.0
	var bullet_w := 20.0
	var text_w := note_size.x - bullet_w
	var gap := 9.0
	var avail := note_size.y - top
	var px := note_tip_font
	while px > 11:
		var tot := 0.0
		for t in tips:
			tot += f.get_multiline_string_size(String(t), HORIZONTAL_ALIGNMENT_LEFT, text_w, px).y * 1.12 + gap
		if tot - gap <= avail:
			break
		px -= 1
	var y := top
	for t in tips:
		var h := f.get_multiline_string_size(String(t), HORIZONTAL_ALIGNMENT_LEFT, text_w, px).y * 1.12
		var b := _mk_label("•", px, note_bullet_color)
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.position = Vector2(2, y)
		b.size = Vector2(bullet_w, h)
		_note_box.add_child(b)
		var l := _mk_label(String(t), px, note_ink)
		l.position = Vector2(bullet_w, y)
		l.size = Vector2(text_w, h)
		_note_box.add_child(l)
		y += h + gap
