class_name Minimap
extends Control
## Circular competitive radar around the player: FOV vision cone, Undetectable
## perk stealth, Advanced UAV directional arrows, and Counter-UAV NO SIGNAL jam.

const METRES := 24.0
const REVEAL_SECONDS := 1.5
const BASE := 186.0
const CIRCLE_STEPS := 48

var controller: MatchController

var _seen: Dictionary[Combatant, float] = {}
var _scan_left := 0.0
var _circle_poly := PackedVector2Array()
var _circle_radius := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply()
	Settings.changed.connect(_apply)


func _apply() -> void:
	custom_minimum_size = Vector2.ONE * BASE * Settings.radar_size
	size = custom_minimum_size
	_rebuild_circle()


func _rebuild_circle() -> void:
	_circle_radius = size.x * 0.5 - 2.0
	var centre := size * 0.5
	_circle_poly = PackedVector2Array()
	for i in CIRCLE_STEPS:
		var angle := TAU * float(i) / float(CIRCLE_STEPS)
		_circle_poly.append(centre + Vector2(cos(angle), sin(angle)) * _circle_radius)


func _process(delta: float) -> void:
	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan_left = 0.2
		for other in controller.combatants:
			if other is Bot and other.alive and not controller.player.is_enemy(other) and is_instance_valid((other as Bot).target):
				_seen[(other as Bot).target] = other.clock
	queue_redraw()


func _draw() -> void:
	var centre := size * 0.5
	var radius := _circle_radius
	if radius <= 2.0:
		return
	var player := controller.player
	var viewer: Combatant = player.spectating if player.spectating != null else player
	var scale_ := radius / METRES * Settings.radar_zoom
	var turn := viewer.global_rotation.y if Settings.radar_rotate else 0.0
	var view := Transform2D(turn, Vector2.ONE * scale_, 0.0, centre) * Transform2D(0.0, -_flat(viewer.global_position))

	# Circular dark radar disc.
	draw_circle(centre, radius, Color(0.04, 0.06, 0.075, 0.78))

	# Enemy Counter-UAV jamming: NO SIGNAL static overlay.
	if controller.enemy_jam_left > 0.0:
		_draw_jammed(centre, radius)
		return

	# Clipped arena geometry inside the circular disc.
	for rect: Rect2 in controller.arena.footprints:
		var poly := PackedVector2Array([
			view * rect.position,
			view * Vector2(rect.end.x, rect.position.y),
			view * rect.end,
			view * Vector2(rect.position.x, rect.end.y),
		])
		for clipped in Geometry2D.intersect_polygons(poly, _circle_poly):
			if clipped.size() >= 3 and not Geometry2D.triangulate_polygon(clipped).is_empty():
				draw_colored_polygon(clipped, Color(0.45, 0.52, 0.57, 0.78))

	# Conquest capture circles clipped to disc.
	if Game.mode == Game.Mode.CONQUEST:
		for i in 3:
			var who := controller.point_owner[i]
			var color := MatchController.TEAM_COLORS[who] if who >= 0 else Color(0.8, 0.8, 0.8)
			var spot := view * _flat(Arena.CONQUEST_POINTS[i])
			var r := MatchController.CAPTURE_RADIUS * scale_
			if spot.distance_to(centre) < radius + r:
				var zone := PackedVector2Array()
				for s in 16:
					var a := TAU * float(s) / 16.0
					zone.append(spot + Vector2(cos(a), sin(a)) * r)
				for clipped in Geometry2D.intersect_polygons(zone, _circle_poly):
					if clipped.size() >= 3 and not Geometry2D.triangulate_polygon(clipped).is_empty():
						draw_colored_polygon(clipped, Color(color, 0.42))

	# Subtle range ring & forward FOV vision cone.
	draw_arc(centre, radius * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.09), 1.0, true)
	_draw_fov_cone(centre, radius * 0.86, 0.0 if Settings.radar_rotate else -viewer.global_rotation.y)

	# Bomb sites & bomb icon clamped to circular rim.
	if controller.rounds != null:
		for i in Arena.BOMB_SITES.size():
			_letter(_edge(view * _flat(Arena.BOMB_SITES[i]), centre, radius - 14.0), "AB"[i], UI.ACCENT)
		_draw_bomb(view, viewer, centre, radius)

	var uav_up := controller.uav_left > 0.0 or controller.advanced_uav_left > 0.0
	var adv_uav := controller.advanced_uav_left > 0.0
	for other in controller.combatants:
		if other == viewer or not other.alive:
			continue
		var enemy := player.is_enemy(other)
		if enemy:
			var radar_sweep := uav_up and other.perk != Game.Perk.UNDETECTABLE
			var firing := other.clock - other.last_shot_at <= REVEAL_SECONDS
			var seen_at: float = _seen.get(other, -99.0)
			var spotted := other.clock - seen_at <= 0.5
			if not radar_sweep and not firing and not spotted:
				continue
		var at := view * _flat(other.global_position)
		if enemy and at.distance_to(centre) > radius - 5.0 and not adv_uav:
			continue
		var tint := UI.BAD if enemy else (MatchController.TEAM_COLORS[other.team] if other.team >= 0 else Color.WHITE)
		if enemy and adv_uav:
			_arrow(_edge(at, centre, radius - 8.0), turn - other.global_rotation.y, 6.2, tint)
		elif enemy:
			draw_circle(at, 4.8, tint)
		else:
			_arrow(_edge(at, centre, radius - 8.0), turn - other.global_rotation.y, 5.8, tint)

	# Viewer marker & crisp outer border.
	_arrow(centre, 0.0 if Settings.radar_rotate else -viewer.global_rotation.y, 7.6, Color.WHITE)
	var ring_color := Color(0.25, 0.85, 1.0, 0.55) if adv_uav else (Color(UI.GOOD, 0.5) if uav_up else Color(1, 1, 1, 0.28))
	draw_arc(centre, radius, 0.0, TAU, CIRCLE_STEPS, ring_color, 2.2, true)


func _draw_fov_cone(centre: Vector2, length: float, angle: float) -> void:
	var half := deg_to_rad(Settings.fov * 0.5)
	var cone := PackedVector2Array([centre])
	for step in 13:
		var a := angle - PI * 0.5 + lerpf(-half, half, float(step) / 12.0)
		cone.append(centre + Vector2(cos(a), sin(a)) * length)
	draw_colored_polygon(cone, Color(0.85, 0.94, 1.0, 0.11))


func _draw_jammed(centre: Vector2, radius: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var step := 6.0
	var y := -radius + 4.0
	while y < radius - 4.0:
		var span := sqrt(maxf(radius * radius - y * y, 0.0))
		var noise := fmod(sin(y * 1.7 + t * 23.0) * 43758.5453, 1.0)
		var alpha := 0.08 + absf(noise) * 0.16
		draw_line(centre + Vector2(-span, y), centre + Vector2(span, y), Color(0.75, 0.8, 0.82, alpha), 2.5)
		y += step
	var pulse := 0.55 + 0.45 * sin(t * 9.0)
	var label := tr("NO_SIGNAL")
	var fsize := maxi(roundi(radius * 0.2), 14)
	var text_w := UI.FONT_BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	draw_string_outline(UI.FONT_BOLD, centre + Vector2(-text_w * 0.5, fsize * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 4, Color(0, 0, 0, 0.85))
	draw_string(UI.FONT_BOLD, centre + Vector2(-text_w * 0.5, fsize * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(UI.BAD, pulse))
	draw_arc(centre, radius, 0.0, TAU, CIRCLE_STEPS, Color(UI.BAD, 0.65), 2.5, true)


func _draw_bomb(view: Transform2D, viewer: Combatant, centre: Vector2, radius: float) -> void:
	var bomb := controller.rounds.bomb
	var at := Vector3.INF
	if bomb.state == Bomb.State.PLANTED or (bomb.state == Bomb.State.DROPPED and viewer.team == 1):
		at = bomb.global_position
	elif bomb.state == Bomb.State.CARRIED and viewer.team == 1 and is_instance_valid(bomb.carrier) and bomb.carrier != viewer:
		at = bomb.carrier.global_position
	if at == Vector3.INF:
		return
	var spot := _edge(view * _flat(at), centre, radius - 14.0)
	var tint := UI.BAD if bomb.state == Bomb.State.PLANTED else UI.ACCENT
	draw_texture_rect(UI.icon("bomb"), Rect2(spot - Vector2(11, 19), Vector2(22, 22)), false, tint)


func _arrow(at: Vector2, angle: float, reach: float, color: Color) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in [Vector2(0, -1.15), Vector2(0.8, 0.85), Vector2(0, 0.4), Vector2(-0.8, 0.85)]:
		points.append(at + (point * reach).rotated(angle))
	draw_colored_polygon(points, color)


func _letter(at: Vector2, text: String, color: Color) -> void:
	draw_circle(at, 11.0, Color(0, 0, 0, 0.55))
	draw_string(UI.FONT_BOLD, at + Vector2(-6, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color)


## Keeps important marks inside the circular radar rim.
func _edge(at: Vector2, centre: Vector2, limit: float) -> Vector2:
	var offset := at - centre
	var dist := offset.length()
	if dist > limit and dist > 0.001:
		return centre + offset * (limit / dist)
	return at


func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
