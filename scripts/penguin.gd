extends CharacterBody3D

@export var side_speed: float = 5.0
@export var accel: float = 6.0
@export var decel: float = 8.0
@export var max_speed: float = 24.0
@export var jump_force: float = 8.0
@export var lane_limit: float = 4.5
@export var centrifugal_factor: float = 0.5  # 0 = sin efecto, 1 = máximo
@export var joystick_device: int = 0
@export var joystick_deadzone: float = 0.18
@export var jump_button: JoyButton = JOY_BUTTON_A
@export var accept_any_joypad: bool = true

const SINK_DEPTH: float = 0.7
const SINK_SPEED: float = 6.0
const ESCAPE_SPEED_RATIO: float = 0.25
const JUMP_SFX_PATH: String = "res://sound/sfx/jump.wav"
const DROP_SFX_PATH: String = "res://sound/sfx/drop.wav"

# Rig animation
const WING_FLAP_COUNT: int = 3
const WING_FLAP_SPEED: float = 9.0         # rad/s — velocidad de aleteo
const R_WING_MAX_DEG: float = 65.0
const L_WING_MAX_DEG: float = 65.0
const WING_FLAP_AXIS: Vector3 = Vector3(1.0, 0.0, 0.0)  # bone local X → up/down flap

const FOOT_MAX_RATE: float = 8.0           # rad/s a velocidad máxima
const FOOT_STEP_Z_RADIUS: float = 0.45
const FOOT_STEP_Y_LIFT: float = 0.7 #0.3

enum State { NORMAL, SINKING, TRAPPED }
var _state: State = State.NORMAL
var _sink_target_y: float = 0.0

var forward_speed: float = 0.0
var ground_manager
var _jump_button_was_pressed: bool = false
var _jump_buttons_were_pressed: Dictionary = {}
var _input_debug_timer: float = 0.0
var _xr_right: XRController3D
var _vr_jump_was_pressed: bool = false
var _vr_quit_was_pressed: bool = false
var _jump_sfx: AudioStreamPlayer
var _drop_sfx: AudioStreamPlayer

var _skeleton: Skeleton3D
var _bone_r_wing: int = -1
var _bone_l_wing: int = -1
var _bone_r_foot: int = -1
var _bone_l_foot: int = -1
var _orig_r_wing: Quaternion = Quaternion.IDENTITY
var _orig_l_wing: Quaternion = Quaternion.IDENTITY
var _orig_r_foot: Quaternion = Quaternion.IDENTITY
var _orig_l_foot: Quaternion = Quaternion.IDENTITY
var _orig_r_foot_pos: Vector3 = Vector3.ZERO
var _orig_l_foot_pos: Vector3 = Vector3.ZERO
var _wing_flap_active: bool = false
var _wing_phase: float = 0.0
var _foot_phase: float = 0.0

const GRAVITY: float = -20.0

func _ready() -> void:
	add_to_group("player")
	await get_tree().process_frame
	_strip_imported_scene_helpers()
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	_align_feet_to_floor()
	_xr_right = get_tree().root.find_child("XRControllerRight", true, false) as XRController3D
	_setup_sfx()
	_setup_rig()


func _align_feet_to_floor() -> void:
	var model: Node3D = $PentaroModel
	if not model:
		return
	var min_y := INF
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if not mi:
			continue
		var aabb := mi.get_aabb()
		var local_min_y: float = to_local(mi.to_global(aabb.position)).y
		min_y = minf(min_y, local_min_y)
	if min_y < INF:
		model.position.y -= min_y

func _strip_imported_scene_helpers() -> void:
	var model: Node3D = $PentaroModel
	if not model:
		return
	for child in model.find_children("*", "", true, false):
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

func _play_sfx(player: AudioStreamPlayer) -> void:
	if player and player.stream:
		player.play()

func _physics_process(delta: float) -> void:
	_update_rig(delta)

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
		if _jump_just_pressed():
			forward_speed = max_speed * ESCAPE_SPEED_RATIO
			velocity.y = jump_force
			_state = State.NORMAL
			_play_sfx(_jump_sfx)
			_wing_flap_active = true
			_wing_phase = 0.0
		return

	if not is_on_floor():
		velocity.y += GRAVITY * delta
	elif _jump_just_pressed():
		velocity.y = jump_force
		_play_sfx(_jump_sfx)
		_wing_flap_active = true
		_wing_phase = 0.0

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

func _setup_rig() -> void:
	_skeleton = $PentaroModel/Pentaro_Motion_Rig/Skeleton3D as Skeleton3D
	if not _skeleton:
		push_warning("Penguin: no se encontró Skeleton3D")
		return
	_bone_r_wing = _skeleton.find_bone("R_wing_flap")
	_bone_l_wing = _skeleton.find_bone("L_wing_flap")
	_bone_r_foot = _skeleton.find_bone("R_foot_step")
	_bone_l_foot = _skeleton.find_bone("L_foot_step")
	if _bone_r_wing >= 0: _orig_r_wing = _skeleton.get_bone_pose_rotation(_bone_r_wing)
	if _bone_l_wing >= 0: _orig_l_wing = _skeleton.get_bone_pose_rotation(_bone_l_wing)
	if _bone_r_foot >= 0:
		_orig_r_foot = _skeleton.get_bone_pose_rotation(_bone_r_foot)
		_orig_r_foot_pos = _skeleton.get_bone_pose_position(_bone_r_foot)
	if _bone_l_foot >= 0:
		_orig_l_foot = _skeleton.get_bone_pose_rotation(_bone_l_foot)
		_orig_l_foot_pos = _skeleton.get_bone_pose_position(_bone_l_foot)

func _update_rig(delta: float) -> void:
	if not _skeleton:
		return

	# Alas: aletean 3 veces al saltar (cada flap: 0→max→0)
	if _wing_flap_active:
		_wing_phase += WING_FLAP_SPEED * delta
		var total := float(WING_FLAP_COUNT) * PI
		if _wing_phase >= total:
			_wing_phase = 0.0
			_wing_flap_active = false
			_set_bone_rot(_bone_r_wing, _orig_r_wing, WING_FLAP_AXIS, 0.0)
			_set_bone_rot(_bone_l_wing, _orig_l_wing, WING_FLAP_AXIS, 0.0)
		else:
			var flap_t := sin(fmod(_wing_phase, PI))
			_set_bone_rot(_bone_r_wing, _orig_r_wing, WING_FLAP_AXIS, flap_t * deg_to_rad(R_WING_MAX_DEG))
			_set_bone_rot(_bone_l_wing, _orig_l_wing, WING_FLAP_AXIS, flap_t * deg_to_rad(L_WING_MAX_DEG))

	# Pies: caminan cuando está en el suelo y en movimiento
	if is_on_floor() and forward_speed > 0.0:
		var rate := clampf(forward_speed / max_speed, 0.05, 1.0) * FOOT_MAX_RATE
		_foot_phase += rate * delta
		_set_foot_step(_bone_r_foot, _orig_r_foot, _orig_r_foot_pos, _foot_phase)
		_set_foot_step(_bone_l_foot, _orig_l_foot, _orig_l_foot_pos, _foot_phase + PI)
	else:
		_set_bone_rot(_bone_r_foot, _orig_r_foot, Vector3.RIGHT, 0.0)
		_set_bone_rot(_bone_l_foot, _orig_l_foot, Vector3.RIGHT, 0.0)
		_set_bone_pos(_bone_r_foot, _orig_r_foot_pos)
		_set_bone_pos(_bone_l_foot, _orig_l_foot_pos)

func _set_bone_rot(idx: int, base: Quaternion, axis: Vector3, angle: float) -> void:
	if idx >= 0:
		_skeleton.set_bone_pose_rotation(idx, base * Quaternion(axis, angle))

func _set_bone_pos(idx: int, pose_pos: Vector3) -> void:
	if idx >= 0:
		_skeleton.set_bone_pose_position(idx, pose_pos)

func _set_foot_step(idx: int, base_rot: Quaternion, base_pos: Vector3, phase: float) -> void:
	if idx < 0:
		return
	var offset := Vector3(
		0.0,
		absf(cos(phase)) * FOOT_STEP_Y_LIFT,
		cos(phase) * FOOT_STEP_Z_RADIUS
	)
	_skeleton.set_bone_pose_rotation(idx, base_rot)
	_skeleton.set_bone_pose_position(idx, base_pos + offset)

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
