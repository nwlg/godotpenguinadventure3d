extends CharacterBody3D

signal kingdom_cloud_boosted

@export var side_speed: float = 5.0
@export var accel: float = 6.0
@export var decel: float = 8.0
@export var max_speed: float = 14.45
@export var jump_force: float = 8.0
@export var lane_limit: float = 4.5
@export var centrifugal_factor: float = 0.5  # 0 = sin efecto, 1 = máximo
@export var joystick_device: int = 0
@export var joystick_deadzone: float = 0.18
@export var jump_button: JoyButton = JOY_BUTTON_A
@export var accept_any_joypad: bool = true

const SINK_DEPTH: float = 0.7
const SINK_SPEED: float = 6.0
const ONE_HUD_SPEED_SQUARE_KMH: float = 6.5
const KMH_PER_WORLD_SPEED: float = 3.6
const TRENCH_ESCAPE_FORWARD_SPEED: float = ONE_HUD_SPEED_SQUARE_KMH / KMH_PER_WORLD_SPEED
const JUMP_SFX_PATH: String = "res://sound/sfx/jump.wav"
const DROP_SFX_PATH: String = "res://sound/sfx/drop.wav"
const STUMBLE_SFX_PATH: String = "res://sound/sfx/stumble.wav"
const SUPERPOWER_MUSIC_PATH: String = "res://sound/music/08 - SUPER POWER.mp3"
const SUPERPOWER_DURATION: float = 30.0
const KINGDOM_CLOUD_PATH: String = "res://assets/kingdom_cloud.blend"
const KINGDOM_CLOUD_JUMP_FORCE: float = 2.0
const KINGDOM_CLOUD_GRAVITY: float = -3.0
const KINGDOM_CLOUD_FALL_SPEED: float = -2.2
const KINGDOM_CLOUD_MAX_Y: float = 3 #2.5
const KINGDOM_CLOUD_GROUND_Y: float = 0.5 # 0.75
const KINGDOM_CLOUD_START_Y: float = 1.45
const KINGDOM_CLOUD_OFFSET: Vector3 = Vector3(0.0, -0.35, 0.12)
const KINGDOM_CLOUD_SCALE: float = 0.30
const KINGDOM_CLOUD_SCALE_PULSE_MIN: float = 0.29
const KINGDOM_CLOUD_SCALE_PULSE_MAX: float = 0.31
const KINGDOM_CLOUD_SCALE_PULSE_SEC: float = 0.3
const KINGDOM_CLOUD_MIN_SCALE: float = 0.30
const KINGDOM_CLOUD_ALPHA: float = 0.4
const COLOR_POWER_CHANGES_PER_SEC: float = 12.0
const COLOR_POWER_EMISSION: float = 2.5
const COLOR_POWER_BRIGHTNESS: float = 0.6
const MSX_COLORS: Array[Color] = [
	Color8(0, 0, 0),
	Color8(62, 184, 73),
	Color8(116, 208, 125),
	Color8(89, 85, 224),
	Color8(128, 118, 241),
	Color8(185, 94, 81),
	Color8(101, 219, 239),
	Color8(219, 101, 89),
	Color8(255, 137, 125),
	Color8(204, 195, 94),
	Color8(222, 208, 135),
	Color8(58, 162, 65),
	Color8(183, 102, 181),
	Color8(204, 204, 204),
	Color8(255, 255, 255),
]

const WALK_ANIMATION: StringName = &"walk"
const JUMP_ANIMATION: StringName = &"jump"
const DEATH_ANIMATION: StringName = &"death"
const STUMBLE_LEFT_ANIMATION: StringName = &"stumble_left"
const STUMBLE_RIGHT_ANIMATION: StringName = &"stumble_right"
const WALK_MIN_SPEED_SCALE: float = 0.35
const WALK_MAX_SPEED_SCALE: float = 2.2
const JUMP_ANIMATION_SPEED_SCALE: float = 4.0
const STUMBLE_TOTAL_SECONDS: float = 1.5
const STUMBLE_ANIMATION_REPEATS: float = 3.0
const STUMBLE_PUSH_TOTAL_X: float = 4.0
const STUMBLE_FIRST_PUSH_WEIGHT: float = 0.8
const STUMBLE_SECOND_PUSH_WEIGHT: float = 0.6
const STUMBLE_THIRD_PUSH_WEIGHT: float = 0.4
const STUMBLE_DEBUG_LOG: bool = false
const STUMBLE_DEBUG_AFTER_FRAMES: int = 10
const START_POSITION: Vector3 = Vector3(0.0, 0.72, 0.0)
const START_VISUAL_FLOOR_Y: float = 0.7
const STUMBLE_RECOVERY_VISUAL_FLOOR_Y: float = 0.0

enum State { NORMAL, SINKING, TRAPPED, STUMBLING, DEAD }
var _state: State = State.NORMAL
var _sink_target_y: float = 0.0
var _stumble_time: float = 0.0
var _stumble_direction: float = 0.0
var _stumble_start_x: float = 0.0
var _stumble_target_x: float = 0.0
var _stumble_y: float = 0.0
var _stumble_debug_after_frames_left: int = 0

var forward_speed: float = 0.0
var ground_manager
var enemy_manager
var mound_manager
var rock_manager
var _jump_button_was_pressed: bool = false
var _jump_buttons_were_pressed: Dictionary = {}
var _input_debug_timer: float = 0.0
var _xr_right: XRController3D
var _vr_jump_was_pressed: bool = false
var _vr_quit_was_pressed: bool = false
var _jump_sfx: AudioStreamPlayer
var _drop_sfx: AudioStreamPlayer
var _stumble_sfx: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _normal_music_stream: AudioStream
var _superpower_music_stream: AudioStream
var _kingdom_cloud_scene: PackedScene
var _kingdom_cloud: Node3D
var _kingdom_cloud_timer: float = 0.0
var _kingdom_cloud_active: bool = false
var _kingdom_cloud_velocity_y: float = 0.0
var _kingdom_cloud_scale_time: float = 0.0
var _kingdom_cloud_alpha_mat: StandardMaterial3D
var _kingdom_cloud_alpha_materials: Dictionary = {}
var _color_power_timer: float = 0.0
var _color_power_tick: float = 0.0
var _color_power_index: int = 0
var _color_power_active: bool = false
var _color_power_mat: StandardMaterial3D
var _player_mesh_materials: Dictionary = {}

var _model_animation_player: AnimationPlayer
var _current_model_animation: StringName = &""
var _walk_animation_name: StringName = &""
var _jump_animation_name: StringName = &""
var _death_animation_name: StringName = &""
var _stumble_left_animation_name: StringName = &""
var _stumble_right_animation_name: StringName = &""
var _model_base_y: float = NAN

const GRAVITY: float = -20.0

func _ready() -> void:
	add_to_group("player")
	await get_tree().process_frame
	_strip_imported_scene_helpers()
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	enemy_manager = get_tree().get_first_node_in_group("enemy_manager")
	mound_manager = get_tree().get_first_node_in_group("mound_manager")
	rock_manager = get_tree().get_first_node_in_group("rock_manager")
	_align_feet_to_floor(START_VISUAL_FLOOR_Y)
	_xr_right = get_tree().root.find_child("XRControllerRight", true, false) as XRController3D
	_setup_sfx()
	_setup_music()
	_setup_kingdom_cloud()
	_setup_model_animation()
	reset_for_stage_start()


func _align_feet_to_floor(floor_y: float) -> void:
	var model: Node3D = $PentaroModel
	if not model:
		return
	if is_nan(_model_base_y):
		_model_base_y = model.position.y
	else:
		model.position.y = _model_base_y
	var min_y := INF
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if not mi:
			continue
		var aabb := mi.get_aabb()
		for corner in _aabb_corners(aabb):
			var local_min_y: float = to_local(mi.to_global(corner)).y
			min_y = minf(min_y, local_min_y)
	if min_y < INF:
		var target_local_y := floor_y - position.y
		model.position.y += target_local_y - min_y

func _aabb_corners(aabb: AABB) -> Array[Vector3]:
	var start := aabb.position
	var end := aabb.position + aabb.size
	return [
		Vector3(start.x, start.y, start.z),
		Vector3(end.x, start.y, start.z),
		Vector3(start.x, end.y, start.z),
		Vector3(end.x, end.y, start.z),
		Vector3(start.x, start.y, end.z),
		Vector3(end.x, start.y, end.z),
		Vector3(start.x, end.y, end.z),
		Vector3(end.x, end.y, end.z),
	]

func _strip_imported_scene_helpers() -> void:
	var model: Node3D = $PentaroModel
	if not model:
		return
	for child in model.find_children("*", "", true, false):
		if child is Camera3D or child is Light3D:
			child.queue_free()

func activate_kingdom_cloud() -> void:
	if not _kingdom_cloud_scene:
		return
	if _color_power_active:
		_deactivate_color_power(false)
	if not _kingdom_cloud or not is_instance_valid(_kingdom_cloud):
		_kingdom_cloud = _kingdom_cloud_scene.instantiate() as Node3D
		_kingdom_cloud.name = "KingdomCloud"
		_strip_helpers_from(_kingdom_cloud)
		for child in _kingdom_cloud.find_children("*", "MeshInstance3D", true, false):
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_kingdom_cloud)
	_kingdom_cloud.position = KINGDOM_CLOUD_OFFSET
	_kingdom_cloud.scale = Vector3.ONE * KINGDOM_CLOUD_SCALE
	_kingdom_cloud.visible = true
	_kingdom_cloud_timer = SUPERPOWER_DURATION
	_kingdom_cloud_active = true
	_kingdom_cloud_velocity_y = 0.0
	_kingdom_cloud_scale_time = 0.0
	position.y = maxf(position.y, KINGDOM_CLOUD_START_Y)
	_apply_kingdom_cloud_alpha()
	_play_superpower_music()

func activate_color_power() -> void:
	if _kingdom_cloud_active:
		_deactivate_kingdom_cloud(false)
	if not _color_power_mat:
		_color_power_mat = StandardMaterial3D.new()
		_color_power_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		_color_power_mat.emission_enabled = true
		_color_power_mat.roughness = 0.2
	if _player_mesh_materials.is_empty():
		_capture_player_materials()
	_color_power_timer = SUPERPOWER_DURATION
	_color_power_tick = 0.0
	_color_power_active = true
	_apply_color_power_color()
	_play_superpower_music()

func has_active_superpower() -> bool:
	return _kingdom_cloud_active or _color_power_active

func has_active_color_power() -> bool:
	return _color_power_active

func _setup_kingdom_cloud() -> void:
	_kingdom_cloud_scene = load(KINGDOM_CLOUD_PATH) as PackedScene
	if not _kingdom_cloud_scene:
		push_warning("Penguin: no se pudo cargar kingdom_cloud.blend")

func _setup_music() -> void:
	_music_player = get_tree().root.find_child("Music", true, false) as AudioStreamPlayer
	if _music_player:
		_normal_music_stream = _music_player.stream
	_superpower_music_stream = load(SUPERPOWER_MUSIC_PATH) as AudioStream
	if not _superpower_music_stream:
		push_warning("Penguin: no se pudo cargar 08 - SUPER POWER.mp3")

func _strip_helpers_from(node: Node) -> void:
	for child in node.find_children("*", "", true, false):
		if child is Camera3D or child is Light3D:
			child.queue_free()

func enter_trench() -> void:
	if _state != State.NORMAL or not is_on_floor():
		return
	forward_speed = 0.0
	velocity = Vector3.ZERO
	_sink_target_y = position.y - SINK_DEPTH
	_state = State.SINKING
	_play_sfx(_drop_sfx)

func enter_stumble(direction: float) -> void:
	if _state != State.NORMAL:
		return
	if not is_on_floor() or _kingdom_cloud_active:
		return
	if is_zero_approx(direction):
		return
	_state = State.STUMBLING
	_stumble_time = 0.0
	_stumble_direction = signf(direction)
	_stumble_start_x = position.x
	_stumble_target_x = clampf(position.x + _stumble_direction * STUMBLE_PUSH_TOTAL_X, -lane_limit, lane_limit)
	_stumble_y = position.y
	forward_speed = 0.0
	velocity = Vector3.ZERO
	_debug_log_stumble("start")
	_play_sfx(_stumble_sfx)
	_play_stumble_animation(_stumble_direction)

func reset_for_stage_start() -> void:
	_state = State.NORMAL
	_sink_target_y = 0.0
	_stumble_time = 0.0
	_stumble_direction = 0.0
	_stumble_y = START_POSITION.y
	_stumble_debug_after_frames_left = 0
	forward_speed = 0.0
	velocity = Vector3.ZERO
	position = START_POSITION
	_jump_buttons_were_pressed.clear()
	_jump_button_was_pressed = false
	_vr_jump_was_pressed = false
	if _kingdom_cloud_active:
		_deactivate_kingdom_cloud(false)
	if _color_power_active:
		_deactivate_color_power(false)
	_reset_model_pose()
	_align_feet_to_floor(START_VISUAL_FLOOR_Y)

func play_death() -> void:
	_state = State.DEAD
	forward_speed = 0.0
	velocity = Vector3.ZERO
	if _kingdom_cloud_active:
		_deactivate_kingdom_cloud(false)
	if _color_power_active:
		_deactivate_color_power(false)
	_play_death_animation()

func stop_for_stage_rest() -> void:
	_state = State.NORMAL
	_sink_target_y = 0.0
	_stumble_time = 0.0
	_stumble_direction = 0.0
	_stumble_y = position.y
	_stumble_debug_after_frames_left = 0
	forward_speed = 0.0
	velocity = Vector3.ZERO
	if _kingdom_cloud_active:
		_deactivate_kingdom_cloud(false)
	if _color_power_active:
		_deactivate_color_power(false)
	_reset_model_pose()
	_align_feet_to_floor(START_VISUAL_FLOOR_Y)

func _setup_sfx() -> void:
	_jump_sfx = AudioStreamPlayer.new()
	_jump_sfx.stream = load(JUMP_SFX_PATH) as AudioStream
	_jump_sfx.volume_db = 0.0
	add_child(_jump_sfx)
	if not _jump_sfx.stream:
		push_warning("Penguin: no se pudo cargar jump.wav")

	_drop_sfx = AudioStreamPlayer.new()
	_drop_sfx.stream = load(DROP_SFX_PATH) as AudioStream
	_drop_sfx.volume_db = 0.0
	add_child(_drop_sfx)
	if not _drop_sfx.stream:
		push_warning("Penguin: no se pudo cargar drop.wav")

	_stumble_sfx = AudioStreamPlayer.new()
	_stumble_sfx.stream = load(STUMBLE_SFX_PATH) as AudioStream
	_stumble_sfx.volume_db = 0.0
	add_child(_stumble_sfx)
	if not _stumble_sfx.stream:
		push_warning("Penguin: no se pudo cargar stumble.wav")

func _play_sfx(player: AudioStreamPlayer) -> void:
	if player and player.stream:
		player.play()

func _physics_process(delta: float) -> void:
	_update_color_power(delta)
	_debug_log_after_stumble()

	if _xr_right:
		var quit_pressed := _xr_right.is_button_pressed("primary_click")
		if quit_pressed and not _vr_quit_was_pressed:
			get_tree().quit()
		_vr_quit_was_pressed = quit_pressed

	if _state == State.SINKING:
		position.y = move_toward(position.y, _sink_target_y, SINK_SPEED * delta)
		if position.y <= _sink_target_y + 0.01:
			position.y = _sink_target_y
			_state = State.TRAPPED
		return

	if _state == State.TRAPPED:
		_play_jump_animation()
		if _jump_just_pressed():
			forward_speed = TRENCH_ESCAPE_FORWARD_SPEED
			velocity.y = jump_force
			_state = State.NORMAL
			_play_sfx(_jump_sfx)
			_play_jump_animation()
		return

	if _state == State.STUMBLING:
		_update_stumble(delta)
		return

	if _state == State.DEAD:
		velocity = Vector3.ZERO
		forward_speed = 0.0
		return

	if _kingdom_cloud_active:
		_update_kingdom_cloud(delta)
		_update_model_animation()
		return

	if not is_on_floor():
		velocity.y += GRAVITY * delta
	elif _jump_just_pressed():
		velocity.y = jump_force
		_play_sfx(_jump_sfx)
		_play_jump_animation()

	var speed_axis := _speed_axis()
	if speed_axis > 0.0:
		forward_speed = minf(forward_speed + accel * delta, max_speed)
	elif speed_axis < 0.0:
		forward_speed = maxf(forward_speed - decel * delta, 0.0)

	var lateral: float = _lateral_axis() * side_speed

	if ground_manager and forward_speed > 0.0:
		lateral -= ground_manager.road_curve_velocity(forward_speed) * centrifugal_factor

	velocity.x = lateral
	velocity.z = 0.0
	move_and_slide()

	position.x = clampf(position.x, -lane_limit, lane_limit)
	_update_model_animation()

func _update_kingdom_cloud(delta: float) -> void:
	_kingdom_cloud_timer -= delta
	_update_kingdom_cloud_scale(delta)
	if _jump_just_pressed():
		_kingdom_cloud_velocity_y = KINGDOM_CLOUD_JUMP_FORCE
		kingdom_cloud_boosted.emit()
		_play_sfx(_jump_sfx)
		_play_jump_animation()

	_kingdom_cloud_velocity_y = maxf(_kingdom_cloud_velocity_y + KINGDOM_CLOUD_GRAVITY * delta, KINGDOM_CLOUD_FALL_SPEED)
	position.y += _kingdom_cloud_velocity_y * delta
	if position.y > KINGDOM_CLOUD_MAX_Y:
		position.y = KINGDOM_CLOUD_MAX_Y
		_kingdom_cloud_velocity_y = minf(_kingdom_cloud_velocity_y, 0.0)

	var speed_axis := _speed_axis()
	if speed_axis > 0.0:
		forward_speed = minf(forward_speed + accel * delta, max_speed)
	elif speed_axis < 0.0:
		forward_speed = maxf(forward_speed - decel * delta, 0.0)

	var lateral: float = _lateral_axis() * side_speed
	if ground_manager and forward_speed > 0.0:
		lateral -= ground_manager.road_curve_velocity(forward_speed) * centrifugal_factor
	position.x = clampf(position.x + lateral * delta, -lane_limit, lane_limit)
	velocity = Vector3.ZERO

	if position.y <= KINGDOM_CLOUD_GROUND_Y:
		position.y = KINGDOM_CLOUD_GROUND_Y
		_deactivate_kingdom_cloud()
	elif _kingdom_cloud_timer <= 0.0:
		_deactivate_kingdom_cloud()

func _update_kingdom_cloud_scale(delta: float) -> void:
	if not _kingdom_cloud or not is_instance_valid(_kingdom_cloud):
		return
	_kingdom_cloud_scale_time += delta
	var phase := TAU * _kingdom_cloud_scale_time / KINGDOM_CLOUD_SCALE_PULSE_SEC
	var pulse_t := (sin(phase) + 1.0) * 0.5
	var pulse := lerpf(KINGDOM_CLOUD_SCALE_PULSE_MIN, KINGDOM_CLOUD_SCALE_PULSE_MAX, pulse_t)
	var scale_value := maxf(
		KINGDOM_CLOUD_MIN_SCALE,
		KINGDOM_CLOUD_SCALE + pulse
	)
	_kingdom_cloud.scale = Vector3.ONE * scale_value

func _apply_kingdom_cloud_alpha() -> void:
	if not _kingdom_cloud_alpha_mat:
		_kingdom_cloud_alpha_mat = StandardMaterial3D.new()
		_kingdom_cloud_alpha_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_kingdom_cloud_alpha_mat.albedo_color = Color(1.0, 1.0, 1.0, KINGDOM_CLOUD_ALPHA)
		_kingdom_cloud_alpha_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_kingdom_cloud_alpha_mat.roughness = 0.35
	_apply_alpha_to_meshes($PentaroModel)
	_apply_alpha_to_meshes(_kingdom_cloud)

func _apply_alpha_to_meshes(root: Node) -> void:
	if not root:
		return
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if not mi:
			continue
		if not _kingdom_cloud_alpha_materials.has(mi):
			_kingdom_cloud_alpha_materials[mi] = mi.material_override
		mi.material_override = _kingdom_cloud_alpha_mat

func _restore_kingdom_cloud_alpha() -> void:
	for mesh in _kingdom_cloud_alpha_materials.keys():
		var mi := mesh as MeshInstance3D
		if is_instance_valid(mi):
			mi.material_override = _kingdom_cloud_alpha_materials[mesh]
	_kingdom_cloud_alpha_materials.clear()

func _deactivate_kingdom_cloud(restore_music: bool = true) -> void:
	_kingdom_cloud_active = false
	_kingdom_cloud_timer = 0.0
	_kingdom_cloud_velocity_y = 0.0
	_restore_kingdom_cloud_alpha()
	if _kingdom_cloud and is_instance_valid(_kingdom_cloud):
		_kingdom_cloud.visible = false
		_kingdom_cloud.scale = Vector3.ONE * KINGDOM_CLOUD_SCALE
	velocity = Vector3.ZERO
	if restore_music:
		_restore_normal_music_if_no_superpower()

func _play_superpower_music() -> void:
	if not _music_player or not _superpower_music_stream:
		return
	if _music_player.stream == _superpower_music_stream:
		return
	_music_player.stop()
	_music_player.stream = _superpower_music_stream
	if _music_player.stream is AudioStreamMP3:
		(_music_player.stream as AudioStreamMP3).loop = true
	_music_player.play()

func _restore_normal_music() -> void:
	if not _music_player or not _normal_music_stream:
		return
	if _music_player.stream == _normal_music_stream and _music_player.playing:
		return
	_music_player.stop()
	_music_player.stream = _normal_music_stream
	_music_player.play()

func _restore_normal_music_if_no_superpower() -> void:
	if not _kingdom_cloud_active and not _color_power_active:
		_restore_normal_music()

func _update_color_power(delta: float) -> void:
	if not _color_power_active:
		return
	_color_power_timer -= delta
	_color_power_tick += delta
	var tick_time := 1.0 / COLOR_POWER_CHANGES_PER_SEC
	while _color_power_tick >= tick_time:
		_color_power_tick -= tick_time
		_color_power_index = (_color_power_index + 1) % MSX_COLORS.size()
		_apply_color_power_color()
	if enemy_manager and enemy_manager.has_method("check_player_power_hit"):
		enemy_manager.check_player_power_hit(global_position + Vector3(0.0, 0.8, 0.0))
	if mound_manager and mound_manager.has_method("check_player_power_hit"):
		mound_manager.check_player_power_hit(global_position + Vector3(0.0, 0.8, 0.0))
	if rock_manager and rock_manager.has_method("check_player_power_hit"):
		rock_manager.check_player_power_hit(global_position + Vector3(0.0, 0.8, 0.0))
	if _color_power_timer <= 0.0:
		_deactivate_color_power()

func _capture_player_materials() -> void:
	var model: Node3D = $PentaroModel
	if not model:
		return
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		var surfaces: Array = []
		if mi.mesh:
			for surface in range(mi.mesh.get_surface_count()):
				surfaces.append(mi.get_surface_override_material(surface))
		_player_mesh_materials[mi] = {
			"material_override": mi.material_override,
			"surface_overrides": surfaces,
		}

func _apply_color_power_color() -> void:
	if not _color_power_mat:
		return
	var color := MSX_COLORS[_color_power_index] * COLOR_POWER_BRIGHTNESS
	color.a = 1.0
	_color_power_mat.albedo_color = color
	_color_power_mat.emission = color
	_color_power_mat.emission_energy_multiplier = COLOR_POWER_EMISSION
	for mesh in _player_mesh_materials.keys():
		var mi := mesh as MeshInstance3D
		if is_instance_valid(mi):
			mi.material_override = _color_power_mat

func _deactivate_color_power(restore_music: bool = true) -> void:
	_color_power_active = false
	_color_power_timer = 0.0
	for mesh in _player_mesh_materials.keys():
		var mi := mesh as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var data: Dictionary = _player_mesh_materials[mesh]
		mi.material_override = data["material_override"]
		var surfaces: Array = data["surface_overrides"]
		if mi.mesh:
			for surface in range(mini(mi.mesh.get_surface_count(), surfaces.size())):
				mi.set_surface_override_material(surface, surfaces[surface])
	if restore_music:
		_restore_normal_music_if_no_superpower()

func _vr_right_stick_axis(axis: StringName) -> float:
	if not _xr_right:
		return 0.0
	var v := _xr_right.get_vector2("primary")
	var value := v.x if axis == &"x" else v.y
	return 0.0 if absf(value) < joystick_deadzone else value

func _lateral_axis() -> float:
	var keyboard := Input.get_axis("ui_left", "ui_right")
	var joystick := _strongest_joy_axis(JOY_AXIS_LEFT_X)
	var vr := _vr_right_stick_axis(&"x")
	var best := keyboard
	if absf(joystick) > absf(best): best = joystick
	if absf(vr) > absf(best): best = vr
	return best

func _speed_axis() -> float:
	var keyboard := Input.get_axis("ui_down", "ui_up")
	var joystick := -_strongest_joy_axis(JOY_AXIS_LEFT_Y)
	var vr := _vr_speed_axis()
	var best := keyboard
	if absf(joystick) > absf(best): best = joystick
	if absf(vr) > absf(best): best = vr
	return best

func _vr_speed_axis() -> float:
	if not _xr_right:
		return 0.0
	var accelerate := _xr_right.is_button_pressed("by_button")
	var brake := _xr_right.is_button_pressed("ax_button")
	if accelerate == brake:
		return 0.0
	return 1.0 if accelerate else -1.0

func _strongest_joy_axis(axis: JoyAxis) -> float:
	var strongest := 0.0
	for device in _joypad_devices():
		var value := Input.get_joy_axis(device, axis)
		if absf(value) > absf(strongest):
			strongest = value
	return 0.0 if absf(strongest) < joystick_deadzone else strongest

func _joypad_devices() -> Array[int]:
	if not accept_any_joypad:
		return [joystick_device]
	var devices: Array[int] = []
	for device in Input.get_connected_joypads():
		devices.append(device)
	if devices.is_empty():
		devices.append(joystick_device)
	return devices

func _setup_model_animation() -> void:
	_model_animation_player = $PentaroModel.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not _model_animation_player:
		push_warning("Penguin: no se encontró AnimationPlayer en PentaroModel")
		return
	_walk_animation_name = _find_model_animation([WALK_ANIMATION])
	if _walk_animation_name != &"":
		var walk := _model_animation_player.get_animation(_walk_animation_name)
		walk.loop_mode = Animation.LOOP_LINEAR
	else:
		push_warning("Penguin: no se encontró la animación walk")
	_jump_animation_name = _find_model_animation([JUMP_ANIMATION])
	if _jump_animation_name != &"":
		var jump := _model_animation_player.get_animation(_jump_animation_name)
		jump.loop_mode = Animation.LOOP_LINEAR
	else:
		push_warning("Penguin: no se encontró la animación jump")
	_death_animation_name = _find_model_animation([DEATH_ANIMATION])
	if _death_animation_name != &"":
		var death := _model_animation_player.get_animation(_death_animation_name)
		death.loop_mode = Animation.LOOP_NONE
	else:
		push_warning("Penguin: no se encontró la animación death")
	_stumble_left_animation_name = _find_model_animation([STUMBLE_LEFT_ANIMATION])
	if _stumble_left_animation_name != &"":
		var stumble_left := _model_animation_player.get_animation(_stumble_left_animation_name)
		stumble_left.loop_mode = Animation.LOOP_LINEAR
	else:
		push_warning("Penguin: no se encontró la animación stumble_left")
	_stumble_right_animation_name = _find_model_animation([STUMBLE_RIGHT_ANIMATION])
	if _stumble_right_animation_name != &"":
		var stumble_right := _model_animation_player.get_animation(_stumble_right_animation_name)
		stumble_right.loop_mode = Animation.LOOP_LINEAR
	else:
		push_warning("Penguin: no se encontró la animación stumble_right")
	_reset_model_pose()

func _update_model_animation() -> void:
	if not _model_animation_player:
		return
	if not is_on_floor() or _kingdom_cloud_active:
		_play_jump_animation()
		return
	if forward_speed > 0.05:
		var speed_t := clampf(forward_speed / max_speed, 0.0, 1.0)
		var speed_scale := lerpf(WALK_MIN_SPEED_SCALE, WALK_MAX_SPEED_SCALE, speed_t)
		_play_model_animation(_walk_animation_name, speed_scale, 0.12)
	else:
		_stop_model_animation()

func _play_jump_animation() -> void:
	_play_model_animation(_jump_animation_name, JUMP_ANIMATION_SPEED_SCALE, 0.05)

func _play_death_animation() -> void:
	_play_model_animation(_death_animation_name, 1.0, 0.05)

func _play_stumble_animation(direction: float) -> void:
	var animation_name := _stumble_right_animation_name if direction > 0.0 else _stumble_left_animation_name
	var animation := _model_animation_player.get_animation(animation_name) if _model_animation_player and _model_animation_player.has_animation(animation_name) else null
	var speed_scale := STUMBLE_ANIMATION_REPEATS
	if animation and animation.length > 0.0:
		speed_scale = animation.length * STUMBLE_ANIMATION_REPEATS / STUMBLE_TOTAL_SECONDS
	_play_model_animation(animation_name, speed_scale, 0.04)

func _update_stumble(delta: float) -> void:
	_stumble_time = minf(_stumble_time + delta, STUMBLE_TOTAL_SECONDS)
	var t := _stumble_time / STUMBLE_TOTAL_SECONDS
	var stumble_x := lerpf(_stumble_start_x, _stumble_target_x, _stumble_progress(t))
	position.x = stumble_x
	velocity = Vector3(0.0, -0.1, 0.0)
	move_and_slide()
	position.x = stumble_x
	_play_stumble_animation(_stumble_direction)
	if _stumble_time >= STUMBLE_TOTAL_SECONDS:
		position.x = _stumble_target_x
		forward_speed = TRENCH_ESCAPE_FORWARD_SPEED
		_debug_log_stumble("finish_before_normal")
		_state = State.NORMAL
		_stumble_time = 0.0
		_stumble_direction = 0.0
		_reset_model_pose()
		_align_feet_to_floor(STUMBLE_RECOVERY_VISUAL_FLOOR_Y)
		_debug_log_stumble("finish_after_reset")
		_stumble_debug_after_frames_left = STUMBLE_DEBUG_AFTER_FRAMES

func _stumble_progress(t: float) -> float:
	var clamped_t := clampf(t, 0.0, 1.0)
	var third := 1.0 / 3.0
	var total_weight := STUMBLE_FIRST_PUSH_WEIGHT + STUMBLE_SECOND_PUSH_WEIGHT + STUMBLE_THIRD_PUSH_WEIGHT
	if total_weight <= 0.0:
		return clamped_t
	var first_weight := STUMBLE_FIRST_PUSH_WEIGHT / total_weight
	var second_weight := STUMBLE_SECOND_PUSH_WEIGHT / total_weight
	var third_weight := STUMBLE_THIRD_PUSH_WEIGHT / total_weight
	if clamped_t < third:
		return first_weight * smoothstep(0.0, third, clamped_t)
	if clamped_t < third * 2.0:
		return first_weight + second_weight * smoothstep(third, third * 2.0, clamped_t)
	return first_weight + second_weight + third_weight * smoothstep(third * 2.0, 1.0, clamped_t)

func _debug_log_after_stumble() -> void:
	if not STUMBLE_DEBUG_LOG or _stumble_debug_after_frames_left <= 0:
		return
	_debug_log_stumble("after_%02d" % (STUMBLE_DEBUG_AFTER_FRAMES - _stumble_debug_after_frames_left + 1))
	_stumble_debug_after_frames_left -= 1

func _debug_log_stumble(label: String) -> void:
	if not STUMBLE_DEBUG_LOG:
		return
	var model := $PentaroModel as Node3D
	var animation_name := String(_current_model_animation)
	var animation_position := -1.0
	if _model_animation_player:
		animation_name = String(_model_animation_player.current_animation)
		animation_position = _model_animation_player.current_animation_position
	print(
		"STUMBLE_DEBUG ",
		label,
		" state=", State.keys()[_state],
		" pos=", position,
		" vel=", velocity,
		" on_floor=", is_on_floor(),
		" model_y=", model.position.y,
		" visual_min_y=", _visual_min_y(),
		" start_visual_floor_y=", START_VISUAL_FLOOR_Y,
		" stumble_recovery_visual_floor_y=", STUMBLE_RECOVERY_VISUAL_FLOOR_Y,
		" anim=", animation_name,
		" anim_pos=", animation_position,
		" forward_speed=", forward_speed
	)

func _visual_min_y() -> float:
	var model: Node3D = $PentaroModel
	if not model:
		return INF
	var min_y := INF
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if not mi:
			continue
		var aabb := mi.get_aabb()
		for corner in _aabb_corners(aabb):
			min_y = minf(min_y, to_local(mi.to_global(corner)).y + position.y)
	return min_y

func _play_model_animation(animation_name: StringName, speed_scale: float, blend: float) -> void:
	if not _model_animation_player or not _model_animation_player.has_animation(animation_name):
		return
	_model_animation_player.speed_scale = 1.0
	if _current_model_animation != animation_name or not _model_animation_player.is_playing():
		_model_animation_player.play(animation_name, blend, speed_scale)
	else:
		_model_animation_player.play(animation_name, -1.0, speed_scale)
	_current_model_animation = animation_name

func _find_model_animation(candidates: Array[StringName]) -> StringName:
	if not _model_animation_player:
		return &""
	for candidate in candidates:
		if _model_animation_player.has_animation(candidate):
			return candidate
	var animation_names := _model_animation_player.get_animation_list()
	for candidate in candidates:
		var wanted := String(candidate).to_lower()
		for animation_name in animation_names:
			var normalized := String(animation_name).to_lower()
			if normalized == wanted or normalized.ends_with("|" + wanted) or normalized.ends_with("/" + wanted):
				return animation_name
	return &""

func _stop_model_animation() -> void:
	if not _model_animation_player:
		return
	if _model_animation_player.is_playing():
		_model_animation_player.stop()
	if _current_model_animation != &"" and _model_animation_player.has_animation(_current_model_animation):
		_model_animation_player.seek(0.0, true)
	_current_model_animation = &""

func _reset_model_pose() -> void:
	if not _model_animation_player:
		return
	var neutral_animation := _walk_animation_name
	if neutral_animation == &"":
		neutral_animation = _jump_animation_name
	if neutral_animation != &"" and _model_animation_player.has_animation(neutral_animation):
		_model_animation_player.play(neutral_animation)
		_model_animation_player.seek(0.0, true)
		_model_animation_player.stop(true)
	else:
		_model_animation_player.stop(false)
	_current_model_animation = &""

func _jump_just_pressed() -> bool:
	if Input.is_action_just_pressed("ui_accept"):
		return true
	var buttons: Array[JoyButton] = [
		jump_button,
		JOY_BUTTON_B,
		JOY_BUTTON_X,
		JOY_BUTTON_Y,
		JOY_BUTTON_RIGHT_SHOULDER,
	]
	var any_just_pressed := false
	for device in _joypad_devices():
		for button in buttons:
			var key := "%s:%s" % [device, button]
			var pressed := Input.is_joy_button_pressed(device, button)
			if pressed and not bool(_jump_buttons_were_pressed.get(key, false)):
				any_just_pressed = true
			_jump_buttons_were_pressed[key] = pressed
	if _xr_right:
		var vr_pressed := _xr_right.is_button_pressed("trigger_click")
		if vr_pressed and not _vr_jump_was_pressed:
			any_just_pressed = true
		_vr_jump_was_pressed = vr_pressed
	return any_just_pressed
