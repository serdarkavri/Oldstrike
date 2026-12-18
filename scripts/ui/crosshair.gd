class_name Crosshair
extends Control
## Draws the player's crosshair. Used by the HUD and by the settings preview.

## Extra opening in pixels while moving and firing.
var opening := 0.0
var on_enemy := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Settings.changed.connect(queue_redraw)


func _draw() -> void:
	if Settings.crosshair_style == 2:
		return
	var unit := get_viewport_rect().size.y / 480.0
	var length := roundf(Settings.crosshair_size * unit)
	var thick := maxf(roundf(Settings.crosshair_thickness * unit), 1.0)
	var gap := maxf(roundf((4.0 + Settings.crosshair_gap) * unit), 0.0) + opening
	var edge := Settings.crosshair_outline
	var color := Settings.crosshair_tint()
	if on_enemy and Settings.crosshair_enemy_red:
		color = Color(1.0, 0.16, 0.12, color.a)
	var bars: Array[Rect2] = []
	if length > 0.0:
		bars.append(Rect2(gap, -thick * 0.5, length, thick))
		bars.append(Rect2(-gap - length, -thick * 0.5, length, thick))
		bars.append(Rect2(-thick * 0.5, gap, thick, length))
		if not Settings.crosshair_tee:
			bars.append(Rect2(-thick * 0.5, -gap - length, thick, length))
	if Settings.crosshair_dot:
		bars.append(Rect2(-thick * 0.5, -thick * 0.5, thick, thick))
	var centre := (size * 0.5).round()
	if edge > 0.0:
		for bar in bars:
			draw_rect(Rect2(bar.position + centre, bar.size).grow(edge), Color(0, 0, 0, color.a * 0.85))
	for bar in bars:
		draw_rect(Rect2(bar.position + centre, bar.size), color)
