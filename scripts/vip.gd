extends Control
## The VIP client, drawn with simple shapes. mood: 0 neutral, 1 happy, 2 amused, 3 angry.

var mood := 0


func set_mood(m: int) -> void:
	mood = m
	queue_redraw()


func _draw() -> void:
	var ink := Color(0.1, 0.08, 0.1)
	draw_rect(Rect2(30, 150, 160, 170), Color(0.12, 0.12, 0.2))
	draw_colored_polygon(PackedVector2Array([Vector2(90, 150), Vector2(130, 150), Vector2(110, 235)]), Color.WHITE)
	draw_colored_polygon(PackedVector2Array([Vector2(104, 160), Vector2(116, 160), Vector2(120, 215), Vector2(110, 230), Vector2(100, 215)]), Color(0.75, 0.1, 0.15))
	draw_circle(Vector2(110, 100), 55.0, Color(0.9, 0.72, 0.58))
	draw_rect(Rect2(66, 84, 38, 24), ink)
	draw_rect(Rect2(116, 84, 38, 24), ink)
	draw_line(Vector2(104, 92), Vector2(116, 92), ink, 3.0)
	match mood:
		1:
			draw_arc(Vector2(110, 115), 26.0, 0.2, PI - 0.2, 16, ink, 4.0)
		2:
			draw_circle(Vector2(110, 134), 9.0, ink)
		3:
			draw_arc(Vector2(110, 152), 26.0, PI + 0.3, TAU - 0.3, 16, ink, 4.0)
			draw_line(Vector2(66, 76), Vector2(104, 84), ink, 4.0)
			draw_line(Vector2(154, 76), Vector2(116, 84), ink, 4.0)
		_:
			draw_line(Vector2(92, 134), Vector2(128, 134), ink, 4.0)
