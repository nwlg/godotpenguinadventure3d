extends Node3D

const SHOT_SPEED: float = 20.0
const SHOT_RANGE: float = 10.0
const SHOT_COOLDOWN: float = 0.5
const SHOT_SCALE: float = 0.25
const SHOT_SCALE_END: float = 0.45
const SHOT_BODY_OFFSET: float = 0.9
const SHOT_SFX_PATH: String = "res://sound/sfx/shot.wav"

var _shot_scene: PackedScene
var _shot_sfx: AudioStreamPlayer
var _active_shots: Array[Dictionary] = []
var _cooldown: float = 0.0
var _xr_right: XRController3D
var _grip_was_pressed: bool = false
var _m_was_pressed: bool = false
var target: Node3D
var enemy_manager: Node3D
var mound_manager: Node3D

func _ready() -> void:
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	enemy_manager = get_tree().get_first_node_in_group("enemy_manager")
	mound_manager = get_tree().get_first_node_in_group("mound_manager")
	_xr_right = get_tree().root.find_child("XRControllerRight", true, false) as XRController3D
	_shot_scene = load("res://assets/double_shot.blend") as PackedScene
	if not _shot_scene:
		push_warning("ShotManager: no se pudo cargar double_shot.blend")
	_shot_sfx = AudioStreamPlayer.new()
	_shot_sfx.stream = load(SHOT_SFX_PATH) as AudioStream
	_shot_sfx.volume_db = 0.0
	add_child(_shot_sfx)
	if not _shot_sfx.stream:
		push_warning("ShotManager: no se pudo cargar shot.wav")

func _process(delta: float) -> void:
	if not target:
		return
	_cooldown = maxf(_cooldown - delta, 0.0)

	if _shoot_just_pressed() and _cooldown == 0.0:
		_fire()
		_cooldown = SHOT_COOLDOWN

	for i in range(_active_shots.size() - 1, -1, -1):
		var entry: Dictionary = _active_shots[i]
		var shot: Node3D = entry["node"]
		if not is_instance_valid(shot):
			_active_shots.remove_at(i)
			continue
		shot.position.z -= SHOT_SPEED * delta
		var traveled: float = entry["spawn_z"] - shot.position.z
		var t := clampf(traveled / SHOT_RANGE, 0.0, 1.0)
		shot.scale = Vector3.ONE * lerpf(SHOT_SCALE * 1.1, SHOT_SCALE * SHOT_SCALE_END, t)
		if traveled >= SHOT_RANGE:
			shot.queue_free()
			_active_shots.remove_at(i)
			continue
		if enemy_manager and enemy_manager.has_method("check_shot_hit"):
			if enemy_manager.check_shot_hit(shot.global_position):
				shot.queue_free()
				_active_shots.remove_at(i)
				continue
		if mound_manager and mound_manager.has_method("check_shot_hit"):
			if mound_manager.check_shot_hit(shot.global_position):
				shot.queue_free()
				_active_shots.remove_at(i)

func _fire() -> void:
	if not _shot_scene or not target:
		return
	var shot := _shot_scene.instantiate() as Node3D
	shot.rotation_degrees.y = 90.0
	shot.scale = Vector3.ONE * SHOT_SCALE
	for child in shot.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	_apply_emissive_red(shot)
	add_child(shot)
	if _shot_sfx and _shot_sfx.stream:
		_shot_sfx.play()
	# Set global_position AFTER add_child so the scene tree can resolve transforms correctly
	shot.global_position = Vector3(
		target.global_position.x,
		target.global_position.y + SHOT_BODY_OFFSET,
		target.global_position.z
	)
	_active_shots.append({"node": shot, "spawn_z": shot.global_position.z})

func _apply_emissive_red(shot: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.1, 0.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.1, 0.0)
	mat.emission_energy_multiplier = 4.0
	for child in shot.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = mat

func _shoot_just_pressed() -> bool:
	var m_pressed := Input.is_key_pressed(KEY_M)
	var m_just := m_pressed and not _m_was_pressed
	_m_was_pressed = m_pressed

	var grip_just := false
	if _xr_right:
		var grip_pressed := _xr_right.is_button_pressed("grip_click")
		grip_just = grip_pressed and not _grip_was_pressed
		_grip_was_pressed = grip_pressed
	else:
		_grip_was_pressed = false

	return m_just or grip_just
