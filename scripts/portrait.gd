extends "res://scripts/minigame.gd"
## A conversation portrait: the SAME character art the minigames use (same outfits, hair, hats and props),
## cropped to a head-and-shoulders bust. One of these sits on each side of the pre-shot conversation box.
##
## `who` is the spot index (0 ALLEY, 1 WEDDING, 2 PARK, 3 BAR, 4 PARTY) or -1 for the photographer.
## Edit LOOKS below to change a portrait: it only references outfits that already exist in minigame.gd.

# Per character: base color, outfit id, zoom, and where the bust is centred (so tall props like a sun hat fit).
const LOOKS := {
	0: {"col": Color(0.56, 0.58, 0.66), "outfit": "hoodie", "scale": 1.9, "head": Vector2(0, 28)},        # Grey
	1: {"col": Color(0.99, 0.97, 0.98), "outfit": "bride", "scale": 1.7, "head": Vector2(0, 26)},         # Ruby The Bride
	2: {"col": Color(0.42, 0.64, 0.96), "outfit": "dolores", "scale": 1.3, "head": Vector2(-10, 36)},   # Dolores
	3: {"col": Color(0.96, 0.95, 0.97), "outfit": "bartender", "scale": 1.9, "head": Vector2(0, 28)},    # Bartender Jackson
	4: {"col": Color(0.56, 0.76, 0.97), "outfit": "stacy", "scale": 1.7, "head": Vector2(0, 26)},        # Party Animal Stacy
	-1: {"col": Color(0.9, 0.5, 0.35), "outfit": "photographer", "scale": 1.55, "head": Vector2(0, 16)},  # the photographer (you)
}

var who := 0
var speaking := false     # the mouth moves while true
var dimmed := false


func _init() -> void:
	super._init()
	clip_contents = true
	active = false


func configure(spot: int) -> void:
	who = spot
	queue_redraw()


func set_state(is_speaking: bool, is_dimmed: bool) -> void:
	speaking = is_speaking
	dimmed = is_dimmed
	modulate = Color(1, 1, 1, 0.5 if is_dimmed else 1.0)
	queue_redraw()


func _process(_delta: float) -> void:
	if speaking:
		queue_redraw()   # animate the bob and the mouth


func _draw() -> void:
	var look: Dictionary = LOOKS.get(who, LOOKS[0])
	var tm := Time.get_ticks_msec() / 1000.0
	var s: float = float(look.scale) * 0.62
	var yo := sin(tm * 7.0) * 2.0 if speaking else 0.0
	var mouth := 2 if (speaking and int(tm * 10.0) % 2 == 0) else 0
	var base: Color = look.col
	var outfit: String = look.outfit
	var shift: Vector2 = look.head
	# a soft pastel disc behind the bust
	draw_circle(size * Vector2(0.5, 0.62), size.x * 0.58, Color(0.95, 0.9, 1.0, 0.85))
	# place the figure so the head sits in the upper middle and the shoulders are cropped by the frame
	var c: Vector2 = Vector2(size.x * 0.5, size.y * 0.5 + yo) + shift
	match outfit:
		"bride":
			draw_bride(c, s, 1.0, 0, mouth)
		"photographer":
			draw_person(c, s, base, 1.0, 0, mouth, 0.0, "")
			_photographer_extras(c, s)
		_:
			draw_person(c, s, base, 1.0, 0, mouth, 0.0, outfit)   # Dolores keeps her sun hat + umbrella from the outfit


## Hair and a camera held up in front, so the photographer reads as "you" next to the characters.
func _photographer_extras(c: Vector2, s: float) -> void:
	draw_arc(c + Vector2(0, -8) * s, 30.0 * s, PI * 1.02, PI * 1.98, 16, Color(0.3, 0.18, 0.12), 12.0 * s)
	draw_rect(Rect2(c + Vector2(-26, 36) * s, Vector2(52, 30) * s), Color(0.3, 0.27, 0.36))
	draw_circle(c + Vector2(0, 51) * s, 10.5 * s, Color(0.62, 0.8, 0.95))
	draw_circle(c + Vector2(0, 51) * s, 5.0 * s, Color(0.9, 0.96, 1.0))
