class_name StreakTray
extends Control
## Right-edge 3-slot vertical circular killstreak widget (from gd.html Zone 7).
## Displays earned, active (pulsing), and next upcoming streaks.

const RADIUS := 24.0
const STEP := 60.0
const TAGS: Dictionary[StringName, String] = {
	&"uav": "UAV",
	&"counter_uav": "JAM",
	&"advanced_uav": "AUAV",
	&"haste": "HST",
	&"super_soldier": "SUP",
	&"nuke": "NUK",
}

var controller: MatchController
var player: Player


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(68.0, STEP * 3.0 + 12.0)
	size = custom_minimum_size


func _process(_delta: float) -> void:
	visible = controller != null and controller.rounds == null and not Game.hardcore \
			and controller.phase != MatchController.Phase.OVER and player != null and player.alive
	if visible:
		queue_redraw()


func _draw() -> void:
	var slots := _build_slots()
	var t := Time.get_ticks_msec() * 0.001
	var cx := size.x * 0.5
	for i in slots.size():
		var item: Dictionary = slots[i]
		var centre := Vector2(cx, RADIUS + 6.0 + float(i) * STEP)
		var state: String = item["state"]
		var tag: String = TAGS.get(item["id"], "STR")
		var fill := Color(0.05, 0.07, 0.09, 0.62)
		var ring := Color(1, 1, 1, 0.25)
		var text_color := UI.DIM
		if state == "active":
			var pulse := 0.65 + 0.35 * sin(t * 7.0)
			var glow := Color(0.2, 0.85, 1.0) if item["id"] == &"super_soldier" else UI.GOOD
			fill = Color(glow.darkened(0.68), 0.85)
			ring = Color(glow, pulse)
			text_color = Color.WHITE
		elif state == "ready":
			var pulse := 0.72 + 0.28 * sin(t * 5.0)
			fill = Color(UI.ACCENT.darkened(0.65), 0.88)
			ring = Color(UI.ACCENT, pulse)
			text_color = UI.ACCENT.lightened(0.25)
		draw_circle(centre, RADIUS, fill)
		draw_arc(centre, RADIUS, 0.0, TAU, 36, ring, 2.4, true)
		var progress: float = item["progress"]
		if state == "next" and progress > 0.0:
			draw_arc(centre, RADIUS, -PI * 0.5, -PI * 0.5 + TAU * clampf(progress, 0.0, 1.0), 28, UI.ACCENT, 2.8, true)
		var sub: String = item["sub"]
		var tw := UI.FONT_BOLD.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(UI.FONT_BOLD, centre + Vector2(-tw * 0.5, 2.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, text_color)
		if sub != "":
			var sw := UI.FONT.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(UI.FONT, centre + Vector2(-sw * 0.5, 14.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, text_color)


func _build_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	# 1. Active timed streaks first.
	var active_pairs: Array[Array] = [
		[&"super_soldier", player.super_soldier_left, MatchController.SUPER_SECONDS],
		[&"haste", player.haste_left, MatchController.HASTE_SECONDS],
		[&"advanced_uav", controller.advanced_uav_left, MatchController.AUAV_SECONDS],
		[&"counter_uav", controller.counter_uav_left, MatchController.CUAV_SECONDS],
		[&"uav", controller.uav_left, MatchController.UAV_SECONDS],
	]
	for pair in active_pairs:
		if float(pair[1]) > 0.0 and result.size() < 3:
			result.append({
				"id": pair[0],
				"state": "active",
				"progress": float(pair[1]) / float(pair[2]),
				"sub": "%ds" % ceili(float(pair[1])),
			})
	# 2. Earned ready streaks.
	for i in range(controller.pending_streaks.size() - 1, -1, -1):
		if result.size() >= 3:
			break
		var id: StringName = controller.pending_streaks[i]
		result.append({
			"id": id,
			"state": "ready",
			"progress": 1.0,
			"sub": Settings.binding_name(&"killstreak") if not Settings.uses_touch() else "GO",
		})
	# 3. Upcoming thresholds based on current streak.
	for spec in MatchController.KILLSTREAKS:
		if result.size() >= 3:
			break
		var id: StringName = spec[0]
		var need := controller.streak_threshold(int(spec[1]), player)
		if player.streak < need:
			var already := false
			for existing in result:
				if existing["id"] == id:
					already = true
					break
			if not already:
				result.append({
					"id": id,
					"state": "next",
					"progress": float(player.streak) / float(maxi(need, 1)),
					"sub": "%d/%d" % [player.streak, need],
				})
	return result
