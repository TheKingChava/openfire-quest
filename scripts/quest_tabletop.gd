## Quest 3 mixed-reality setup and Touch-controller bindings for the tabletop match.
class_name QuestTabletop
extends Node

signal presence_changed(present: bool)

## Full map width on the table, in metres, before the player resizes it.
const TABLE_SIZE := 1.2
const TABLE_POSITION := Vector3(0.0, 0.74, -0.65)
const MIN_ZOOM := 0.25
const MAX_ZOOM := 12.0
const START_ZOOM := (MIN_ZOOM + MAX_ZOOM) * 0.5
## The docked screen grows with the map only this far; past it, it would be out of reach.
const PANEL_MAX_ZOOM := 4.0
const FOLLOW_SETTING := "tabletop_follow"
const LEFT_HAND_SETTING := "quest_left_hand_mode"
const WRIST_WIDTH := 0.22
const STICK_DEADZONE := 0.18
const POOL_DEADZONE := 0.55
## Metres of gaze added to the head-to-vehicle line, and steering per radian off the way the stick points.
const HEAD_GAZE_PULL := 0.2
const STEER_GAIN := 2.5
## Stick this far off the nose backs up; once backing, it keeps on down to the second angle.
const REVERSE_START := deg_to_rad(150.0)
const REVERSE_KEEP := deg_to_rad(120.0)
## The pre-option Quest default is the common baseline in both graphics modes.
const EYE_RESOLUTION := 1.30
const CHASE_SCALE := 0.25
const SPAWN_PAN_SPEED := 1.2  # metres per second
## Startup panel width; during a match its full width matches the map's long edge.
const PANEL_WIDTH := 1.2
## Seconds between scroll steps while the right stick is held on the screen.
const SCROLL_EVERY := 0.08
var passthrough_enabled := false
var left_controller: XRController3D
var right_controller: XRController3D
var _button_states := {}
var _pool_direction := ""
var _game: Node3D
var _spawn_focus := false
var _centered_table := false
var _panel: MeshInstance3D
var _panel_placed := false
var _map_half := Vector3.ONE
var _dock_edge := Vector3.ZERO
var _needs_spawn := true
var _spawn_wait := 0.25
var _placement_telemetry_pending := false
var _window: Viewport
var _keyboard: QuestKeyboard
var _laser: MeshInstance3D
## Where on the window the laser last pointed, in its own pixels.
var _pointed := Vector2.ZERO
var _clicking := false
var _trigger_was := false
var _scroll_wait := 0.0
var _camera: XRCamera3D
var _origin: XROrigin3D
var _headset: SubViewport
var _chase_requested := false
var _chasing := false
## The vehicle the left stick is backing up, by instance id (0: none).
var _reversing_id := 0
var _chase_yaw := 0.0
var _chase_head_origin := Vector3.ZERO
var _chase_head_yaw := 0.0
var _chase_recenter_pending := false
var _warmed := false
## Where the middle of the islands sits in the room.
var _table_position := TABLE_POSITION
## Full unrevealed map bounds for the dock and clipping, in game units.
var _map_center := Vector3.ZERO
var _map_extent := 256.0
var _playable_center := Vector3.ZERO
var _playable_half := Vector3.ONE
## The map point held over the table's centre: the islands' middle, or the vehicle with "Keep vehicle centered".
var _follow_at := Vector3.ZERO
var _wrist: MeshInstance3D
var _zoom := START_ZOOM
var _yaw := 0.0
var _grip_count := 0
var _grab_mid := Vector3.ZERO
var _grab_spread := 0.0
var _grab_angle := 0.0
var _table_start := Vector3.ZERO
var _zoom_start := 1.0
var _yaw_start := 0.0
var _dock_frame_locked := false
var _dock_frame_override := Transform3D.IDENTITY
var _dock_frame_start := Transform3D.IDENTITY
var _dock_scale_start := 1.0


func initialize(viewport: Viewport, original: bool = false) -> bool:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var xr_interface := XRServer.find_interface("OpenXR")
	if xr_interface == null:
		push_error("Meta Quest export could not find the OpenXR interface.")
		return false
	set_eye_resolution(original)
	if not xr_interface.is_initialized() and not xr_interface.initialize():
		push_error("OpenXR could not initialize. Check the Quest runtime and Android XR export settings.")
		return false
	if xr_interface is OpenXRInterface:
		print("Quest eye buffer: ", xr_interface.get_render_target_size(), " (", xr_interface.render_target_size_multiplier, "x)")
		xr_interface.pose_recentered.connect(_request_spawn)
		xr_interface.user_presence_changed.connect(func(present: bool) -> void: presence_changed.emit(present))
		xr_interface.session_focussed.connect(func() -> void: presence_changed.emit(true))
		xr_interface.session_stopping.connect(func() -> void: presence_changed.emit(false))
		xr_interface.session_visible.connect(func() -> void: presence_changed.emit(false))
	XRServer.reference_frame_changed.connect(_request_spawn)

	# The headset view is its own viewport; the window only draws the 2D screens, shown in the room on a panel.
	var headset := SubViewport.new()
	headset.name = "Headset"
	headset.use_xr = true
	headset.audio_listener_enable_3d = true
	headset.msaa_3d = Viewport.MSAA_2X
	headset.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var blend_modes := xr_interface.get_supported_environment_blend_modes()
	passthrough_enabled = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND in blend_modes
	if passthrough_enabled:
		xr_interface.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
		headset.transparent_bg = true
	else:
		if XRInterface.XR_ENV_BLEND_MODE_OPAQUE in blend_modes:
			xr_interface.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE
		push_warning("OpenXR passthrough is unavailable; check the OpenXR Vendors plugin and Quest runtime.")

	add_child(headset)
	_headset = headset
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.audio_listener_enable_3d = false
	RenderingServer.viewport_set_update_mode(viewport.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	# Menus and the results screen confirm with the right trigger, which arrives as the A button.
	var confirm := InputEventJoypadButton.new()
	confirm.device = -1
	confirm.button_index = JOY_BUTTON_A
	InputMap.action_add_event("ui_accept", confirm)

	var origin := XROrigin3D.new()
	_origin = origin
	origin.name = "XROrigin"
	headset.add_child(origin)
	_window = viewport
	_keyboard = QuestKeyboard.new()
	add_child(_keyboard)
	_keyboard.setup(viewport)
	_panel = _make_panel(viewport)
	_panel.visible = false
	origin.add_child(_panel)
	_wrist = _make_panel(viewport)
	_wrist.name = "WristScreen"
	_wrist.visible = false
	origin.add_child(_wrist)
	_laser = _make_laser()
	origin.add_child(_laser)
	var camera := XRCamera3D.new()
	camera.name = "XRCamera"
	camera.current = true
	origin.add_child(camera)
	_camera = camera
	left_controller = _make_controller(origin, "LeftController", "left_hand")
	right_controller = _make_controller(origin, "RightController", "right_hand")
	if xr_interface is OpenXRInterface:
		_report_eye_resolution(xr_interface)
	return true


static func resolution_scale() -> float:
	return device_resolution_scale(OS.get_model_name())


func left_hand_mode() -> bool:
	return bool(Progress.setting(LEFT_HAND_SETTING, false))


## Persist and apply immediately; call this rather than writing LEFT_HAND_SETTING directly.
func set_left_hand_mode(enabled: bool) -> void:
	if left_hand_mode() == enabled:
		return
	if _clicking and _window != null:
		_click(MOUSE_BUTTON_LEFT, false)
	_clicking = false
	if _laser != null:
		_laser.visible = false
	Progress.set_setting(LEFT_HAND_SETTING, enabled)
	var pointer := _pointing_controller()
	_trigger_was = pointer != null and pointer.get_float("secondary" if enabled else "primary") > 0.3
	_scroll_wait = 0.0
	if _wrist != null:
		_wrist.visible = false


func _pointing_controller() -> XRController3D:
	return left_controller if left_hand_mode() else right_controller


func _wrist_controller() -> XRController3D:
	return right_controller if left_hand_mode() else left_controller


static func device_resolution_scale(model: String) -> float:
	var device := model.to_lower().replace("_", " ")
	if "quest 3" in device:
		return 1.1
	if "quest 2" in device:
		return 0.8
	return 1.0


func eye_resolution_multiplier(_original: bool) -> float:
	return EYE_RESOLUTION * resolution_scale()


func set_eye_resolution(original: bool) -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr is OpenXRInterface:
		var multiplier := eye_resolution_multiplier(original)
		if not is_equal_approx(xr.render_target_size_multiplier, multiplier):
			xr.render_target_size_multiplier = multiplier


func _report_eye_resolution(xr: OpenXRInterface) -> void:
	for i in 2:
		await get_tree().process_frame
	if not xr.is_initialized():
		return
	var requested := xr.get_recommended_target_size()
	var actual := xr.get_render_target_size()
	print("Quest fixed eye buffer: ", actual, "; render size ", requested, "; device ", OS.get_model_name(),
		"; scale ", resolution_scale(), "; multiplier ", xr.render_target_size_multiplier, "; viewport ",
		_headset.size, "; 3D scale ", _headset.scaling_3d_scale, "; VRS ", _headset.vrs_mode,
		"; foveation ", xr.foveation_level, "; dynamic ", xr.foveation_dynamic)
	if actual.x + 1 < requested.x or actual.y + 1 < requested.y or not Vector2(_headset.size).is_equal_approx(actual):
		push_error("Quest fixed eye resolution mismatch: buffer %s, requested %s, viewport %s." % [actual, requested, _headset.size])


func place_game(game: Node3D) -> void:
	_game = game
	_spawn_focus = false
	_centered_table = false
	_dock_frame_locked = false
	_grip_count = 0
	_dock_edge = Vector3.ZERO
	_update_view(0.0)
	_request_spawn()
	_apply()


## Prewarms gameplay materials in an isolated viewport, never in the tracked headset view.
func warm_up() -> void:
	if _warmed or _camera == null:
		return
	_warmed = true
	var warmup := ShaderWarmup.new()
	warmup.own_world_3d = true
	add_child(warmup)


## Keep full-map docking separate from the playable islands' placement; neither depends on exploration.
func frame_map(land: AABB, playable: AABB = AABB()) -> void:
	_dock_frame_locked = false
	_map_center = Vector3(land.get_center().x, 0.0, land.get_center().z)
	_map_half = land.size * 0.5
	_map_extent = maxf(maxf(land.size.x, land.size.z), 1.0)
	var area := land if playable.size == Vector3.ZERO else playable
	_playable_center = Vector3(area.get_center().x, 0.0, area.get_center().z)
	_playable_half = area.size * 0.5
	_dock_edge = Vector3.ZERO  # Game placement happens before this match's bounds are known.
	_follow_at = _playable_center
	_apply()


func table_scale() -> float:
	return TABLE_SIZE / _map_extent * _zoom


func toggle_view() -> void:
	_chase_requested = not _chase_requested


func _read_view_toggle() -> void:
	var view_pressed := right_controller.is_button_pressed("view_mode")
	if view_pressed and not bool(_button_states.get("view_mode", false)):
		toggle_view()
	_button_states["view_mode"] = view_pressed


func _local_vehicle() -> Vehicle:
	if not is_instance_valid(_game) or not (_game is Game):
		return null
	for seat: Game.Seat in (_game as Game).seats:
		if seat.local and seat.state == Game.State.DRIVING and seat.vehicle != null and not seat.vehicle.is_destroyed():
			return seat.vehicle
	return null


## Move the XR origin, never the tracked camera: the user's head remains free to look and lean.
static func chase_pose(space: Transform3D, at: Vector3, heading: float, head: Vector3, yaw: float) -> Transform3D:
	var forward := (space.basis * MapWorld.to_3d(sin(heading), cos(heading))).normalized()
	var rotation := Basis(Vector3.UP, yaw)
	var eye := space * at - forward * 2.5 + Vector3.UP * 1.2
	return Transform3D(rotation, eye - rotation * head)


func _update_view(_delta: float) -> void:
	if _origin == null:
		return
	var vehicle := _local_vehicle()
	_update_respawn_focus(vehicle)
	var chasing := _chase_requested and vehicle != null
	if chasing != _chasing:
		if not chasing and is_instance_valid(_game) and _game is Game:
			for seat: Game.Seat in (_game as Game).seats:
				if seat.local and is_instance_valid(seat.vehicle):
					_follow_at = _chase_vehicle_transform(seat.vehicle).origin
					_follow_at.y = 0.0
					_centered_table = true
					break
		_chasing = chasing
		_chase_recenter_pending = false
		_panel_placed = false
		_apply()
		var xr := XRServer.primary_interface
		if xr != null and passthrough_enabled:
			xr.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE if _chasing else XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
			if _headset != null:
				_headset.transparent_bg = not _chasing
		if not _chasing:
			_origin.transform = Transform3D.IDENTITY
			_request_spawn()
			var head_pose := _head_pose()
			if head_pose != null:
				spawn_from_head(head_pose.get_adjusted_transform(), true)
				if _panel != null:
					_panel.visible = true
		else:
			_needs_spawn = false
			_recenter_chase(vehicle)
	if not _chasing:
		return
	var drawn := _chase_vehicle_transform(vehicle)
	var heading := atan2(-drawn.basis.z.x, drawn.basis.z.z)
	_chase_yaw = _yaw - heading - _chase_head_yaw
	_origin.transform = chase_pose(_game.transform, drawn.origin, heading, _chase_head_origin, _chase_yaw)


func _chase_vehicle_transform(vehicle: Vehicle) -> Transform3D:
	if vehicle.is_inside_tree() and vehicle.is_physics_interpolated_and_enabled():
		return _game.global_transform.affine_inverse() * vehicle.get_global_transform_interpolated()
	return vehicle.transform


func _update_respawn_focus(vehicle: Vehicle) -> void:
	if vehicle != null:
		_spawn_focus = false
	elif is_instance_valid(_game) and _game is Game:
		for seat: Game.Seat in (_game as Game).seats:
			if seat.local and seat.has_pad and seat.state == Game.State.DEAD:
				_spawn_focus = true
				break


func _head_pose() -> XRPose:
	if _camera == null:
		return null
	var tracker := XRServer.get_tracker(_camera.tracker) as XRPositionalTracker
	var pose := tracker.get_pose("default") if tracker != null else null
	return pose if pose != null and pose.has_tracking_data and pose.tracking_confidence != XRPose.XR_TRACKING_CONFIDENCE_NONE else null


func _tracked_head() -> Transform3D:
	var pose := _head_pose()
	# The tracker includes XR reference-frame adjustments, even before the camera node has received its update.
	return pose.get_adjusted_transform() if pose != null else _camera.transform


func _recenter_chase(vehicle: Vehicle) -> void:
	var pose := _head_pose()
	var head := pose.get_adjusted_transform() if pose != null else _camera.transform
	_chase_head_origin = head.origin
	_chase_head_yaw = _head_yaw(head)
	var drawn := _chase_vehicle_transform(vehicle)
	var heading := atan2(-drawn.basis.z.x, drawn.basis.z.z)
	_chase_yaw = _yaw - heading - _chase_head_yaw
	_origin.transform = chase_pose(_game.transform, drawn.origin, heading, _chase_head_origin, _chase_yaw)
	_chase_recenter_pending = pose == null
	if _chase_recenter_pending:
		_spawn_wait = 0.25
	_panel_placed = false


static func _head_yaw(head: Transform3D) -> float:
	var back := head.basis.z
	# Looking past straight down reverses forward-axis yaw; the right axis stays on the player's side.
	if head.basis.y.y > 0.0 and Vector2(back.x, back.z).length_squared() > 0.01:
		return atan2(back.x, back.z)
	return atan2(-head.basis.x.z, head.basis.x.x)


func _request_spawn() -> void:
	_chase_recenter_pending = _chasing
	_needs_spawn = not _chasing
	_spawn_wait = 0.25
	_panel_placed = false
	_placement_telemetry_pending = false
	if _needs_spawn and is_instance_valid(_game):
		_game.visible = false
		if _panel != null:
			_panel.visible = false


## Use the actual room-space headset heading, not the XR origin's initial direction.
func spawn_from_head(head: Transform3D, keep_rotation: bool = false) -> void:
	var forward := -head.basis.z * Vector3(1, 0, 1)
	if forward.length_squared() < 0.01:
		forward = head.basis.y * Vector3(1, 0, 1)
	if forward.length_squared() < 0.01:
		return
	forward = forward.normalized()
	# With the vehicle held at the centre it starts at arm's length; otherwise the whole of the map starts ahead.
	var half := 0.0 if bool(Progress.setting(FOLLOW_SETTING, false)) or _spawn_focus or _centered_table else _playable_half.z * table_scale()
	var distance := maxf(0.85, half + 0.25)
	_table_position = head.origin + forward * distance
	_table_position.y = head.origin.y - 0.65
	if not keep_rotation:
		_yaw = atan2(-forward.x, -forward.z)
	_dock_frame_locked = false
	_needs_spawn = false
	_dock_edge = Vector3.ZERO
	_apply()
	_log_placement("spawn", head)
	_placement_telemetry_pending = true


func _log_placement(stage: String, head: Transform3D) -> void:
	if not is_instance_valid(_game) or not _game.is_inside_tree():
		return
	var pose := _head_pose()
	var origin := _origin.global_transform if _origin != null else Transform3D.IDENTITY
	var tracked := origin * head
	var centre := _game.global_transform * _playable_center
	var forward := -tracked.basis.z * Vector3(1, 0, 1)
	forward = forward.normalized()
	var offset := centre - tracked.origin
	print("Quest placement ", stage, ": raw=", pose.transform if pose != null else head,
		"; adjusted=", head, "; reference=", XRServer.get_reference_frame(), "; origin=", origin,
		"; camera=", _camera.global_transform if _camera != null else tracked,
		"; game=", _game.global_transform, "; playable-local=", _playable_center, "; playable-world=", centre,
		"; forward-m=", offset.dot(forward), "; right-m=", offset.dot(forward.cross(Vector3.UP)),
		"; below-m=", -offset.y, "; zoom=", _zoom)


func _update_spawn(delta: float) -> void:
	if (not _needs_spawn and not _chase_recenter_pending) or not is_instance_valid(_game):
		return
	var pose := _head_pose()
	if pose == null:
		_spawn_wait = 0.25
		return
	_spawn_wait -= delta
	if _spawn_wait <= 0.0:
		var vehicle := _local_vehicle()
		if _chase_recenter_pending:
			if not _chasing or vehicle == null:
				return
			_recenter_chase(vehicle)
		else:
			spawn_from_head(pose.get_adjusted_transform())


## One gripping hand drags the battlefield; two also resize and turn it, about the point between them.
func move_table(hands: PackedVector3Array) -> void:
	if hands.is_empty() or not is_instance_valid(_game):
		_grip_count = 0
		return
	_needs_spawn = false
	var mid := hands[0]
	var spread := 0.0
	var angle := 0.0
	if hands.size() > 1:
		mid = (hands[0] + hands[1]) * 0.5
		spread = hands[0].distance_to(hands[1])
		var across := hands[1] - hands[0]
		angle = atan2(-across.z, across.x)  # heading about the vertical axis
	if hands.size() != _grip_count:
		_grip_count = hands.size()
		_grab_mid = mid
		_grab_spread = maxf(spread, 0.05)
		_grab_angle = angle
		_table_start = _table_position
		_zoom_start = _zoom
		_yaw_start = _yaw
		_dock_frame_start = _table_frame()
		_dock_scale_start = _panel_scale()
		return
	var factor := 1.0
	var turn := 0.0
	if _grip_count > 1:
		factor = clampf(_zoom_start * spread / _grab_spread, MIN_ZOOM, MAX_ZOOM) / _zoom_start
		turn = wrapf(angle - _grab_angle, -PI, PI)
	_zoom = _zoom_start * factor
	_yaw = wrapf(_yaw_start + turn, -PI, PI)
	_table_position = mid + Basis(Vector3.UP, turn) * (_table_start - _grab_mid) * factor
	var dock_center := mid + (_dock_frame_start * _playable_center - _grab_mid) * factor
	var dock_basis := _dock_frame_start.basis.scaled(Vector3.ONE * (_panel_scale() / _dock_scale_start))
	_dock_frame_override = Transform3D(dock_basis, dock_center - dock_basis * _playable_center)
	_dock_frame_locked = true
	_apply()


func _apply() -> void:
	if not is_instance_valid(_game):
		return
	_game.visible = not _needs_spawn or _chasing
	var placed := Basis(Vector3.UP, _yaw).scaled(Vector3.ONE * (CHASE_SCALE if _chasing else table_scale()))
	_game.transform = Transform3D(placed, _table_position - placed * (_playable_center if _chasing else _follow_at))
	RenderingServer.global_shader_parameter_set("tabletop_inverse", _game.transform.affine_inverse())
	RenderingServer.global_shader_parameter_set("tabletop_bounds", Vector4(_map_center.x - _map_half.x, _map_center.z - _map_half.z,
		_map_center.x + _map_half.x, _map_center.z + _map_half.z))
	RenderingServer.global_shader_parameter_set("tabletop_active", true)
	if _panel != null and _camera != null:
		position_panel(_tracked_head())


func _panel_scale() -> float:
	return minf(table_scale(), TABLE_SIZE / _map_extent * PANEL_MAX_ZOOM)


## Where the map would lie unpanned: the docked screen stays put while "Keep vehicle centered" moves the map.
func _table_frame() -> Transform3D:
	if _dock_frame_locked and not _chasing:
		return _dock_frame_override
	var frame := _game.transform
	if not _chasing:
		frame.origin += frame.basis * (_follow_at - _playable_center)
	var shrink := _panel_scale() / table_scale()
	return frame * Transform3D(Basis.from_scale(Vector3.ONE * shrink), _playable_center * (1.0 - shrink))


## Pan (never turn or resize) the map so the driven vehicle stays over the table's centre.
func _update_follow(delta: float) -> void:
	if not is_instance_valid(_game) or _chasing:
		return
	var vehicle := _local_vehicle()
	_update_respawn_focus(vehicle)
	var target := _playable_center
	if _spawn_focus:
		for seat: Game.Seat in (_game as Game).seats:
			if seat.local and seat.has_pad:
				target = MapWorld.to_3d(seat.pad.x, seat.pad.y)
				break
		if not _follow_at.is_equal_approx(target):
			_follow_at = _follow_at.move_toward(target, SPAWN_PAN_SPEED / table_scale() * minf(delta, 0.1))
			_apply()
		return
	if bool(Progress.setting(FOLLOW_SETTING, false)):
		_centered_table = false
		if vehicle != null:
			if vehicle.is_inside_tree() and vehicle.is_physics_interpolated_and_enabled():
				target = _game.global_transform.affine_inverse() * vehicle.get_global_transform_interpolated().origin
			else:
				target = MapWorld.to_3d(vehicle.x, vehicle.z)
			target.y = 0.0
		elif _game is Game:
			for seat: Game.Seat in (_game as Game).seats:
				if seat.local and seat.has_pad:
					target = MapWorld.to_3d(seat.pad.x, seat.pad.y)
					break
		if _follow_at.is_equal_approx(target):
			return
		_follow_at = target
		_apply()
		return
	if _centered_table:
		return
	if _follow_at.is_equal_approx(target):
		return
	# Turning follow off returns to the whole map without a jump.
	_follow_at = _follow_at.move_toward(target, maxf(40.0, _follow_at.distance_to(target) * 3.0) * delta)
	_apply()


## In chase view the dashboard rides on the wrist opposite the pointing hand.
func _update_wrist(head: Transform3D) -> void:
	if _wrist == null:
		return
	var view: PlayerView = null
	var wrist_controller := _wrist_controller()
	if _chasing and not _in_menu() and wrist_controller != null and wrist_controller.get_has_tracking_data():
		for seat: Game.Seat in (_game as Game).seats:
			if seat.local and seat.view != null:
				view = seat.view
				break
	_wrist.visible = view != null
	if view == null:
		return
	var screen := _window.get_visible_rect().size
	var rect := view.bar.console_rect()
	var mesh := _wrist.mesh as QuadMesh
	mesh.size = Vector2(WRIST_WIDTH, WRIST_WIDTH * rect.size.y / maxf(rect.size.x, 1.0))
	var mat := mesh.material as StandardMaterial3D
	mat.uv1_scale = Vector3(rect.size.x / screen.x, rect.size.y / screen.y, 1.0)
	mat.uv1_offset = Vector3(rect.position.x / screen.x, rect.position.y / screen.y, 0.0)
	var at := wrist_controller.transform * Vector3(0.0, 0.06, 0.1)
	var facing := Basis.looking_at(at - head.origin) if at.distance_to(head.origin) > 0.01 and absf((at - head.origin).normalized().y) < 0.99 else Basis.IDENTITY
	_wrist.transform = Transform3D(facing, at)


func _face_panel(at: Vector3, head: Vector3) -> void:
	var facing := Basis.looking_at(at - head) if at.distance_to(head) > 0.01 and absf((at - head).normalized().y) < 0.99 else Basis.IDENTITY
	_panel.transform = Transform3D(facing, at)


## Pick one long edge once per match. Its position and inward-facing orientation then follow only the table.
func position_panel(head: Transform3D) -> void:
	if _chasing:
		# Pause/settings in the chase view stay in front of the player, instead of a distant map-sized screen.
		if not _panel_placed:
			_face_panel(head.origin - head.basis.z * 1.25, head.origin)
			_panel_placed = true
		return
	if is_instance_valid(_game):
		if _needs_spawn:
			_panel.visible = false
			return
		var table := _table_frame()
		if _dock_edge == Vector3.ZERO:
			var local_head := table.affine_inverse() * head.origin - _map_center
			if _map_half.x >= _map_half.z:
				_dock_edge.z = (1.0 if local_head.z < 0.0 else -1.0) * _map_half.z
			else:
				_dock_edge.x = (1.0 if local_head.x < 0.0 else -1.0) * _map_half.x
		var length := maxf(_map_half.x, _map_half.z) * 2.0
		var scale_to_edge := length / PANEL_WIDTH
		var at := _map_center + _dock_edge
		at.y += (_panel.mesh as QuadMesh).size.y * scale_to_edge * 0.5
		_panel.transform = table * Transform3D(Basis.looking_at(_dock_edge.normalized()) * scale_to_edge, at)
	elif not _panel_placed:
		if head.origin.length_squared() < 0.01:
			return  # Wait for the first tracked headset pose before placing the startup menu.
		var forward := -head.basis.z * Vector3(1, 0, 1)
		if forward.length_squared() < 0.01:
			forward = Vector3.FORWARD
		_face_panel(head.origin + forward.normalized() * 1.25 + Vector3.DOWN * 0.15, head.origin)
	_panel_placed = true


## Where a controller pointing along `aim` (its -Z) meets the showing panel, as 0..1 from its top left; null if not.
func panel_point(aim: Transform3D) -> Variant:
	if _panel == null or not _panel.visible:
		return null
	var local := _panel.transform.affine_inverse()
	var from := local * aim.origin
	var dir := local.basis * -aim.basis.z
	if is_zero_approx(dir.z) or -from.z / dir.z < 0.0:
		return null
	var hit := from - dir * (from.z / dir.z)
	var size := (_panel.mesh as QuadMesh).size
	var uv := Vector2(hit.x / size.x + 0.5, 0.5 - hit.y / size.y)
	return uv if uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0 else null


## Whether a menu is up (mission list, settings, pause, results) rather than a match being played.
func _in_menu() -> bool:
	if is_instance_valid(_game) and _game is Game and _game.online_recovering:
		return true
	if not is_instance_valid(_game) or get_tree().paused:
		return true
	if _game is Game and (_game as Game).pause_menu() != null:
		return true  # Online pause doesn't stop the other player's simulation.
	var result: Variant = _game.get("result")
	return result != null and int(result) >= 0


## The selected hand points and clicks; the right stick always scrolls.
## Returns whether the pointing trigger is consumed by the panel.
func _point(trigger: float) -> bool:
	var pointer := _pointing_controller()
	var hit: Variant = panel_point(pointer.transform) if pointer != null and _in_menu() and pointer.get_has_tracking_data() else null
	var down := trigger > (0.3 if _clicking else 0.6)
	_laser.visible = hit != null
	if hit != null:
		_pointed = (hit as Vector2) * _window.get_visible_rect().size
		var target := _panel.transform * _on_quad(hit)
		var from := pointer.position
		var length := maxf(from.distance_to(target), 0.01)
		_laser.transform = Transform3D(Basis.looking_at((target - from) / length).scaled_local(Vector3(1, 1, length)), (from + target) * 0.5)
		var motion := InputEventMouseMotion.new()
		motion.position = _pointed
		motion.global_position = _pointed
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT if _clicking else 0
		_window.push_input(motion, true)
		var stick := right_controller.get_vector2("aim").y
		_scroll_wait -= get_process_delta_time()
		if absf(stick) > POOL_DEADZONE and _scroll_wait <= 0.0:
			_scroll_wait = SCROLL_EVERY
			var wheel := MOUSE_BUTTON_WHEEL_UP if stick > 0.0 else MOUSE_BUTTON_WHEEL_DOWN
			_click(wheel, true)
			_click(wheel, false)
	if not _clicking and hit != null and down and not _trigger_was:
		_clicking = true
		_click(MOUSE_BUTTON_LEFT, true)
	elif _clicking and not down:
		_clicking = false
		_click(MOUSE_BUTTON_LEFT, false)
	_trigger_was = down
	return hit != null or _clicking


func _on_quad(uv: Vector2) -> Vector3:
	var size := (_panel.mesh as QuadMesh).size
	return Vector3((uv.x - 0.5) * size.x, (0.5 - uv.y) * size.y, 0.0)


func _click(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = _pointed
	event.global_position = _pointed
	_window.push_input(event, true)


func _make_laser() -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.002, 0.002, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.85, 0.2, 0.9)
	mat.no_depth_test = true
	mat.render_priority = 101
	mesh.material = mat
	var laser := MeshInstance3D.new()
	laser.name = "Pointer"
	laser.mesh = mesh
	laser.visible = false
	return laser


func _make_panel(window: Viewport) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 100
	mat.albedo_texture = window.get_texture()
	mesh.material = mat
	var fit := func():
		var size := window.get_visible_rect().size
		mesh.size = Vector2(PANEL_WIDTH, PANEL_WIDTH * size.y / maxf(size.x, 1.0))
	fit.call()
	window.size_changed.connect(fit)
	var panel := MeshInstance3D.new()
	panel.name = "ScreenPanel"
	panel.mesh = mesh
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return panel


## The left stick points where to go, as seen from where the player stands: up is away from the head, whichever way
## the vehicle faces and however the table is turned.
func read_vehicle_input(vehicle: Vehicle) -> Dictionary:
	var helicopter := vehicle.kind == "helicopter"
	var drive := _deadzone(left_controller.get_vector2("drive"))
	var aim := _deadzone(right_controller.get_vector2("aim"))
	var input := vehicle_input(
		aim,
		right_controller.get_float("primary"),
		left_controller.get_float("secondary"),
		left_controller.is_button_pressed("tertiary") or right_controller.is_button_pressed("tertiary"),
		helicopter
	)
	if is_instance_valid(_game):
		if _chasing:
			input.merge({"throttle": drive.y, "steer": drive.x}, true)
			return input
		var at := _game.global_transform * MapWorld.to_3d(vehicle.x, vehicle.z)
		var head := _origin.global_transform * _tracked_head() if _origin != null else _tracked_head()
		var reversing := vehicle.get_instance_id() == _reversing_id
		var way := drive_toward(drive, head, at, _game.global_transform.basis, vehicle.heading, vehicle.kind, reversing)
		_reversing_id = vehicle.get_instance_id() if way["throttle"] < 0.0 else 0
		input.merge(way, true)
	return input


static func vehicle_input(aim: Vector2, primary: float, secondary: float, tertiary: bool, helicopter: bool) -> Dictionary:
	return {
		"throttle": 0.0,
		"steer": 0.0,
		"turret": 0.0 if helicopter else clampf(aim.x, -1.0, 1.0),
		"strafe": clampf(aim.x, -1.0, 1.0) if helicopter else 0.0,
		"primary": primary > 0.2,
		"secondary": secondary > 0.2,
		"tertiary": tertiary,
	}


## Throttle and steer that take a vehicle facing `heading`, standing at `at` in the room, the way `stick` points for
## someone whose head is at `head`, over a table turned as `table`. A ground vehicle backs up when the stick points
## about opposite its nose; `reversing` keeps it backing over a wider arc, so it doesn't flip at the boundary.
static func drive_toward(stick: Vector2, head: Transform3D, at: Vector3, table: Basis, heading: float, kind: String, reversing: bool = false) -> Dictionary:
	var push := minf(stick.length(), 1.0)
	if push == 0.0:
		return {"throttle": 0.0, "steer": 0.0}
	# The gaze (the head's up, when looking straight down) settles "away" for a vehicle right under the head.
	var gaze := (head.basis.y - head.basis.z) * Vector3(1, 0, 1)
	var away := ((at - head.origin) * Vector3(1, 0, 1) + gaze.normalized() * HEAD_GAZE_PULL).normalized()
	var wanted := away * stick.y + away.cross(Vector3.UP) * stick.x
	var local := table.inverse() * wanted
	# MapWorld.to_3d mirrors z.
	var error := angle_difference(heading, atan2(local.x, -local.z))
	var back := kind != "helicopter" and absf(error) >= (REVERSE_KEEP if reversing else REVERSE_START)
	if back:
		error = wrapf(error + PI, -PI, PI)  # the tail leads
	var steer := 0.0 if absf(error) < 0.02 else clampf(error * STEER_GAIN, -1.0, 1.0)
	# A tank turns on the spot until it roughly faces the way; a jeep has to drive round.
	var facing := maxf(cos(error), 0.0)
	if kind == "jeep":
		facing = maxf(facing, 0.4)
	return {"throttle": push * (-facing if back else facing), "steer": steer}


func _process(_delta: float) -> void:
	if left_controller == null or right_controller == null:
		return
	if _placement_telemetry_pending:
		_placement_telemetry_pending = false
		_log_placement("camera-frame", _tracked_head())
	_update_spawn(_delta)
	_read_view_toggle()
	_update_view(_delta)
	_update_follow(_delta)
	_update_wrist(_tracked_head())
	RenderingServer.global_shader_parameter_set("quest_sprite_facing", _sprite_facing_active())
	RenderingServer.global_shader_parameter_set("tabletop_active", is_instance_valid(_game))
	_panel.visible = not _chasing or _in_menu()
	if _panel.visible:
		position_panel(_tracked_head())
	else:
		_panel_placed = false
	var gripping: Array = [left_controller, right_controller].filter(func(c: XRController3D) -> bool:
		return c.get_float("table_grip") > 0.5 and c.get_is_active() and c.get_has_tracking_data())
	var hands := PackedVector3Array()
	for controller: XRController3D in gripping:
		hands.append(controller.position)
	move_table(PackedVector3Array() if _chasing else hands)
	var primary := right_controller.get_float("primary")
	var secondary := left_controller.get_float("secondary")
	var left_mode := left_hand_mode()
	var pointing := _point(secondary if left_mode else primary)
	_set_joy_button("primary", JOY_BUTTON_A, primary > 0.2 and not (pointing and not left_mode))
	# X opens pause; A also backs out once a menu is open.
	var back := left_controller.is_button_pressed("back") or (_in_menu() and right_controller.is_button_pressed("back"))
	if back != bool(_button_states.get("back", false)):
		_button_states["back"] = back
		if back and _keyboard and _keyboard.visible:
			_keyboard.close()
		else:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = back
			Input.parse_input_event(key)
	_set_joy_button("secondary", JOY_BUTTON_B, secondary > 0.2 and not (pointing and left_mode))
	_set_joy_button("tertiary", JOY_BUTTON_X, left_controller.is_button_pressed("tertiary") or right_controller.is_button_pressed("tertiary"))
	_set_joy_button("pause", JOY_BUTTON_START, _in_menu() and left_controller.is_button_pressed("pause"))
	_update_pool_direction(Vector2.ZERO if _keyboard and _keyboard.visible else left_controller.get_vector2("drive"))


func _sprite_facing_active() -> bool:
	return is_instance_valid(_game)


func _make_controller(origin: XROrigin3D, node_name: String, hand: String) -> XRController3D:
	var controller := XRController3D.new()
	controller.name = node_name
	controller.tracker = hand
	controller.pose = "aim"  # Godot names the pose of an "aim_pose" action "aim"
	origin.add_child(controller)
	return controller


func _update_pool_direction(stick: Vector2) -> void:
	var next := ""
	if stick.length() >= POOL_DEADZONE:
		if absf(stick.x) > absf(stick.y):
			next = "right" if stick.x > 0.0 else "left"
		else:
			next = "up" if stick.y > 0.0 else "down"
	if next == _pool_direction:
		return
	if _pool_direction != "":
		_set_joy_button("pool_" + _pool_direction, _direction_button(_pool_direction), false)
	if next != "":
		_set_joy_button("pool_" + next, _direction_button(next), true)
	_pool_direction = next


func _set_joy_button(key: String, button: JoyButton, pressed: bool) -> void:
	if bool(_button_states.get(key, false)) == pressed:
		return
	_button_states[key] = pressed
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)


static func _direction_button(direction: String) -> JoyButton:
	match direction:
		"up":
			return JOY_BUTTON_DPAD_UP
		"down":
			return JOY_BUTTON_DPAD_DOWN
		"left":
			return JOY_BUTTON_DPAD_LEFT
		_:
			return JOY_BUTTON_DPAD_RIGHT


static func _deadzone(stick: Vector2) -> Vector2:
	return Vector2.ZERO if stick.length() < STICK_DEADZONE else stick.limit_length(1.0)
