class_name HudOverlay
extends Control
## Drawn over the middle of the picture: crosshair, hit marker, scopes, names,
## damage numbers, hurt direction, flash and smoke.

const NAME_RANGE := 45.0

var player: Player
var crosshair := Crosshair.new()

var _hit_left := 0.0
var _hit_color := Color.WHITE
var _hit_size := 1.0
var _hit_crit := false
var _hurt := 0.0
var _hurt_from := Vector3.ZERO
var _opening := 0.0
var _kick := 0.0
var _nuke_flash := 0.0
## [text, colour, age, offset]
var _numbers: Array[Array] = []
var _vignette := GradientTexture2D.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.fill(self, crosshair)
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.5)
	_vignette.fill_to = Vector2(1.12, 0.5)
	_vignette.gradient = Gradient.new()
	_vignette.gradient.offsets = [0.5, 1.0]
	_vignette.gradient.colors = [Color(0.7, 0.03, 0.02, 0.0), Color(0.7, 0.03, 0.02, 1.0)]


func show_hitmarker(headshot: bool, killed: bool, amount: float) -> void:
	if Game.hardcore:
		return
	if Settings.hit_marker:
		_hit_left = 0.45 if killed else (0.28 if headshot else 0.2)
		_hit_size = 2.1 if killed else (1.75 if headshot else 1.45)
		_hit_crit = killed or headshot
		_hit_color = UI.BAD if killed else (UI.ACCENT if headshot else Color.WHITE)
	if Settings.damage_numbers and amount >= 0.5:
		_numbers.append([str(roundi(amount)), UI.ACCENT if headshot else Color.WHITE, 0.0, Vector2(randf_range(26, 60), randf_range(-44, -14))])


func show_nuke_flash() -> void:
	_nuke_flash = 1.0


## The crosshair opens with every shot.
func kick(data: WeaponData) -> void:
	_kick += 3.0 + data.recoil * 4.0


func show_damage(amount: float, from: Vector3) -> void:
	_hurt = clampf(_hurt + amount / 45.0, 0.35, 1.0)
	_hurt_from = from


func _process(delta: float) -> void:
	_hit_left = maxf(_hit_left - delta, 0.0)
	_hit_size = lerpf(_hit_size, 1.0, 1.0 - exp(-20.0 * delta))
	_hurt = maxf(_hurt - delta * 1.1, 0.0)
	_nuke_flash = maxf(_nuke_flash - delta * 0.45, 0.0)
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-12.0 * delta))
	for number in _numbers:
		number[2] += delta
	_numbers = _numbers.filter(func(number: Array) -> bool: return number[2] < 0.8)
	_update_crosshair(delta)
	queue_redraw()


func _update_crosshair(delta: float) -> void:
	if Game.hardcore:
		crosshair.visible = false
		return
	var state := player.weapon()
	var armed := player.alive and state != null and not player.is_scoped() and not player.busy
	var knife := armed and state.data.is_knife()
	crosshair.visible = armed and state.data.kind != WeaponData.Kind.SNIPER and (knife or player.view_model.aim_blend < 0.5)
	if not crosshair.visible:
		return
	var target := 0.0
	if Settings.crosshair_style == 1 and not knife:
		var half_fov := deg_to_rad(player.camera.fov) * 0.5
		var spread := maxf(player.current_spread(false) - state.data.hip_spread * 0.6, 0.0)
		target = clampf(tan(deg_to_rad(spread)) / tan(half_fov) * size.y * 0.5, 0.0, 110.0)
	_opening = lerpf(_opening, target, 1.0 - exp(-18.0 * delta))
	crosshair.opening = _opening + (_kick if Settings.crosshair_recoil or Settings.crosshair_style == 1 else 0.0)
	crosshair.on_enemy = player.aimed_at != null and player.is_enemy(player.aimed_at)
	crosshair.queue_redraw()


func _draw() -> void:
	var centre := size * 0.5
	_draw_smoke()
	if player.is_scoped():
		var state := player.weapon()
		if state != null and state.attachments.effective_scope(state.data) == WeaponData.Scope.SNIPER:
			_draw_scope(centre)
		else:
			_draw_optic(centre)
	_draw_names()
	_draw_throw()
	if _hit_left > 0.0 and not Game.hardcore:
		var alpha := clampf(_hit_left * 9.0, 0.0, 1.0)
		var color := Color(_hit_color, alpha)
		for direction: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var from := centre + direction * 5.5 * _hit_size
			var to := centre + direction * (17.0 if _hit_crit else 14.0) * _hit_size
			draw_line(from, to, Color(0, 0, 0, alpha * 0.6), 5.5)
			draw_line(from, to, color, 3.0 if _hit_crit else 2.5)
		if _hit_crit:
			draw_arc(centre, 14.0 * _hit_size, 0, TAU, 32, Color(_hit_color, alpha * 0.45), 2.0, true)
	for number in _numbers:
		var fade := 1.0 - smoothstep(0.5, 0.8, number[2])
		var at: Vector2 = centre + number[3] + Vector2(0, -34.0 * number[2])
		draw_string_outline(UI.FONT_BOLD, at, number[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 6, Color(0, 0, 0, 0.6 * fade))
		draw_string(UI.FONT_BOLD, at, number[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(number[1], fade))
	var low := clampf(1.0 - player.health / 40.0, 0.0, 1.0) * 0.45 if player.alive else 0.0
	var red := maxf(_hurt * 0.55, low)
	if red > 0.01:
		draw_texture_rect(_vignette, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, red * 1.6))
	if _hurt > 0.05 and player.alive:
		var local := player.to_local(_hurt_from)
		var angle := atan2(local.x, -local.z) - PI * 0.5
		draw_arc(centre, 120.0, angle - 0.28, angle + 0.28, 16, Color(1.0, 0.15, 0.1, _hurt), 7.0)
	_draw_flash()
	if _nuke_flash > 0.01:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.94, 0.78, clampf(_nuke_flash * 1.25, 0.0, 0.95)))


## Where the grenade in the hand would fly.
func _draw_throw() -> void:
	if not player.holding_grenade:
		return
	const STEP := 0.045
	var camera := player.camera
	var at := camera.global_position + player.look_direction() * 0.6
	var speed := Grenade.launch(player.look_direction(), player.velocity, Input.is_action_pressed("aim"))
	for step in 32:
		var next := at + speed * STEP
		speed.y -= 9.8 * STEP
		var landed := player.controller.effects.blocked(at, next)
		at = next
		if camera.is_position_behind(at):
			return
		var spot := camera.unproject_position(at)
		if landed:
			draw_arc(spot, 11.0, 0, TAU, 28, UI.ACCENT, 3.0, true)
			return
		if step > 1:
			draw_circle(spot, 3.2 - step * 0.05, Color(1, 1, 1, 0.7))


func _draw_scope(centre: Vector2) -> void:
	var radius := size.y * 0.46
	var thickness := size.length()
	# The picture swims a little while walking with the scope up.
	var sway := Vector2(player.velocity.x, player.velocity.z).length()
	for step in 4:
		draw_arc(centre, radius - 4.0 - step * 7.0, 0, TAU, 96, Color(0, 0, 0, 0.5 - step * 0.12), 8.0)
	draw_arc(centre, radius + thickness * 0.5, 0, TAU, 96, Color.BLACK, thickness)
	var ink := Color(0, 0, 0, 0.9 - clampf(sway * 0.1, 0.0, 0.5))
	var width := Settings.scope_line + sway * 1.6
	draw_line(centre - Vector2(radius, 0), centre + Vector2(radius, 0), ink, width)
	draw_line(centre - Vector2(0, radius), centre + Vector2(0, radius), ink, width)
	for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		draw_line(centre + side * radius * 0.45, centre + side * radius, Color.BLACK, width + 5.0)


## Low-power sight: a soft ring and a small red reticle.
func _draw_optic(centre: Vector2) -> void:
	var radius := size.y * 0.56
	for step in 10:
		draw_arc(centre, radius + step * 12.0, 0, TAU, 80, Color(0.01, 0.015, 0.02, 0.1 * (step + 1)), 13.0)
	draw_arc(centre, radius + 120.0 + size.length() * 0.5, 0, TAU, 80, Color(0.01, 0.015, 0.02), size.length())
	var red := Color(1.0, 0.2, 0.12, 0.95)
	draw_arc(centre, 26.0, 0, TAU, 48, Color(red, 0.75), 2.0, true)
	draw_circle(centre, 2.6, red)
	for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		draw_line(centre + side * 26.0, centre + side * 48.0, Color(red, 0.75), 2.0)


## Teammates always, and whoever is under the crosshair.
func _draw_names() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or player.controller.phase == MatchController.Phase.OVER:
		return
	if Settings.teammate_names:
		for other in player.controller.combatants:
			if other == player or other == player.spectating or not other.alive or player.is_enemy(other):
				continue
			var head := other.global_position + Vector3.UP * (other.body_height() + 0.28)
			var distance := camera.global_position.distance_to(head)
			if camera.is_position_behind(head) or distance > NAME_RANGE * 2.0 or distance < 1.6:
				continue
			var spot := camera.unproject_position(head)
			if not Rect2(Vector2.ZERO, size).grow(40.0).has_point(spot):
				continue
			var tint := Color(MatchController.TEAM_COLORS[maxi(other.team, 0)], 0.9 if distance < NAME_RANGE else 0.5)
			draw_colored_polygon(PackedVector2Array([spot, spot + Vector2(-6, -9), spot + Vector2(6, -9)]), tint)
			if distance < NAME_RANGE and not player.is_scoped():
				_text(spot + Vector2(0, -15), other.display_name, 17, tint)
	var aimed := player.aimed_at
	if player.alive and aimed != null:
		var enemy := player.is_enemy(aimed)
		if enemy and Game.hardcore:
			return
		var tint := UI.BAD.lightened(0.15) if enemy else MatchController.TEAM_COLORS[maxi(aimed.team, 0)]
		_text(size * 0.5 + Vector2(0, 74), aimed.display_name, 20, tint)


func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var width := UI.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	at.x -= width * 0.5
	draw_string_outline(UI.FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, color.a * 0.65))
	draw_string(UI.FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_flash() -> void:
	if not player.alive or not player.is_blind():
		return
	var left := player.blind_until - player.clock
	var share := left / maxf(player.blind_seconds, 0.01)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, clampf(share * 1.7, 0.0, 1.0) * clampf(player.blind_seconds, 0.0, 1.0)))


## Standing in smoke: grey all around.
func _draw_smoke() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for cloud: SmokeCloud in get_tree().get_nodes_in_group("smoke"):
		var depth := 1.0 - camera.global_position.distance_to(cloud.global_position) / maxf(cloud.radius(), 0.1)
		if depth > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.72, 0.74, 0.75, smoothstep(0.0, 0.45, depth) * cloud.density() * 0.97))
