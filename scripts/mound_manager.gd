extends Node3D

signal fish_caught

const TILE_LENGTH: float = 30.0
const TRENCH_INTERVAL: float = 2.0 * TILE_LENGTH  # debe coincidir con trench_manager
const SPAWN_Z: float = -4.5 * TILE_LENGTH
const DESPAWN_Z: float = 15.0

const MOUND_X_RIGHT: float = 2.7   # X del mound lado derecho
const MOUND_X_LEFT: float  = 2.7   # X del mound lado izquierdo (se aplica negativo)
const MOUND_SCALE_X: float = 1.0
const MOUND_SCALE_Y: float = 1.0
const MOUND_SCALE_Z: float = 1.0
const FISH_HOLE_X_RIGHT: float = 2.7
const FISH_HOLE_X_LEFT: float = 2.7
const FISH_HOLE_SCALE_X: float = 1.0
const FISH_HOLE_SCALE_Y: float = 1.0
const FISH_HOLE_SCALE_Z: float = 1.0
const FISH_HOLE_Y: float = 0.12
const FISH_HOLE_ROTATION_Y: float = 0.0
const SIDE_BLOCK_Z_MARGIN: float = TILE_LENGTH * 1.25
const FISH_TRIGGER_Z: float = -20.0
const FISH_DURATION: float = 1.9
const FISH_ARC_HEIGHT: float = 5.0
const FISH_ARC_PEAK_T: float = 0.62
const FISH_XZ_AT_PEAK: float = 0.82
const FISH_ASCENT_X_EXP: float = 0.65
const FISH_DESCENT_SPEED_EXP: float = 0.9
const FISH_SHORT_Z_PLANE_TIME: float = 0.72
const FISH_LONG_Z_PLANE_TIME: float = 0.92
const FISH_SCALE: float = 0.55
const FISH_Y: float = 0.35
const FISH_ROTATION_Y: float = 0.0
const FISH_COLLISION_RADIUS: float = 0.9
const FISH_SHORT_LAND_X: float = 2.6
const FISH_LONG_LAND_X: float = 1.6

const PROP_MOUND: int = 0
const PROP_FISH_HOLE: int = 1
const SIDE_RIGHT: int = 1
const SIDE_LEFT: int = -1
const SPAWN_SEQUENCE: Array[Dictionary] = [
	{"prop": PROP_MOUND, "sides": [SIDE_RIGHT]},
	{"prop": PROP_MOUND, "sides": [SIDE_LEFT]},
	{"prop": PROP_MOUND, "sides": [SIDE_RIGHT, SIDE_LEFT]},
	{"prop": PROP_FISH_HOLE, "sides": [SIDE_RIGHT]},
	{"prop": PROP_FISH_HOLE, "sides": [SIDE_LEFT]},
	{"prop": PROP_FISH_HOLE, "sides": [SIDE_RIGHT, SIDE_LEFT]},
]

const CATCH_FISH_SFX_PATH: String = "res://sound/sfx/catch_fish.wav"

var target
var ground_manager
var trench_manager
var mound_scene: PackedScene
var fish_hole_scene: PackedScene
var fish_scene: PackedScene
var _catch_fish_sfx: AudioStreamPlayer

# Primer mound: un tile después de la primera trench
var _next_mound_dist: float = TRENCH_INTERVAL + TILE_LENGTH
var _cycle: int = 0

var _active: Array[Node3D] = []
var _base_x: Array[float] = []
var _active_fish: Array[Dictionary] = []

func _ready() -> void:
	add_to_group("mound_manager")
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	trench_manager = get_tree().get_first_node_in_group("trench_manager")
	mound_scene = load("res://assets/mound.blend") as PackedScene
	if not mound_scene:
		push_warning("MoundManager: no se pudo cargar mound.blend")
	fish_hole_scene = load("res://assets/fish_hole.blend") as PackedScene
	if not fish_hole_scene:
		push_warning("MoundManager: no se pudo cargar fish_hole.blend")
	fish_scene = load("res://assets/fish.blend") as PackedScene
	if not fish_scene:
		push_warning("MoundManager: no se pudo cargar fish.blend")
	_catch_fish_sfx = AudioStreamPlayer.new()
	_catch_fish_sfx.stream = load(CATCH_FISH_SFX_PATH) as AudioStream
	_catch_fish_sfx.volume_db = 0.0
	add_child(_catch_fish_sfx)

func _process(delta: float) -> void:
	if not target or not ground_manager:
		return
	var fwd: float = target.forward_speed
	var dist: float = ground_manager.total_distance

	if dist >= _next_mound_dist:
		var step: Dictionary = SPAWN_SEQUENCE[_cycle]
		for side in step["sides"]:
			_spawn(int(step["prop"]), int(side))
		_cycle = (_cycle + 1) % SPAWN_SEQUENCE.size()
		_next_mound_dist += TRENCH_INTERVAL

	for i in range(_active.size() - 1, -1, -1):
		var m: Node3D = _active[i]
		m.position.z += fwd * delta
		m.position.x = _base_x[i] + ground_manager.road_x_at(maxf(-m.position.z, 0.0))
		_update_fish_hole(m)
		if m.position.z > DESPAWN_Z:
			m.queue_free()
			_active.remove_at(i)
			_base_x.remove_at(i)

	_update_active_fish(delta, fwd)

func _spawn(prop: int, side: int) -> void:
	if _is_side_blocked(side):
		return

	var scene := _scene_for_prop(prop)
	if not scene:
		return

	var m := scene.instantiate() as Node3D
	for child in m.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	for child in m.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var base_x := _base_x_for_prop(prop, side)
	m.position = Vector3(base_x + ground_manager.road_x_at(maxf(-SPAWN_Z, 0.0)), _y_for_prop(prop), SPAWN_Z)
	m.scale = _scale_for_prop(prop)
	if prop == PROP_FISH_HOLE:
		m.rotation.y = FISH_HOLE_ROTATION_Y
	m.set_meta("prop", prop)
	m.set_meta("side", side)
	m.set_meta("prev_z", m.position.z)
	m.set_meta("fish_fired", false)
	add_child(m)
	_active.append(m)
	_base_x.append(base_x)

func _is_side_blocked(side: int) -> bool:
	if trench_manager and trench_manager.has_method("is_side_occupied"):
		return trench_manager.is_side_occupied(side, SPAWN_Z, SIDE_BLOCK_Z_MARGIN)
	return false

func _scene_for_prop(prop: int) -> PackedScene:
	if prop == PROP_FISH_HOLE:
		return fish_hole_scene
	return mound_scene

func _base_x_for_prop(prop: int, side: int) -> float:
	if prop == PROP_FISH_HOLE:
		return FISH_HOLE_X_RIGHT if side > 0 else -FISH_HOLE_X_LEFT
	return MOUND_X_RIGHT if side > 0 else -MOUND_X_LEFT

func _scale_for_prop(prop: int) -> Vector3:
	if prop == PROP_FISH_HOLE:
		return Vector3(FISH_HOLE_SCALE_X, FISH_HOLE_SCALE_Y, FISH_HOLE_SCALE_Z)
	return Vector3(MOUND_SCALE_X, MOUND_SCALE_Y, MOUND_SCALE_Z)

func _y_for_prop(prop: int) -> float:
	if prop == PROP_FISH_HOLE:
		return FISH_HOLE_Y
	return 0.0

func _update_fish_hole(hole: Node3D) -> void:
	if int(hole.get_meta("prop", PROP_MOUND)) != PROP_FISH_HOLE:
		return
	if hole.get_meta("fish_fired", false):
		return
	var prev_z: float = hole.get_meta("prev_z", hole.position.z)
	hole.set_meta("prev_z", hole.position.z)
	if prev_z < FISH_TRIGGER_Z and hole.position.z >= FISH_TRIGGER_Z:
		hole.set_meta("fish_fired", true)
		_spawn_fish_from_hole(hole)

func _spawn_fish_from_hole(hole: Node3D) -> void:
	if not fish_scene or not target:
		return

	var side: int = int(hole.get_meta("side", SIDE_RIGHT))
	var player_on_hole_side := signf(target.position.x) == float(side)
	if is_zero_approx(target.position.x):
		player_on_hole_side = false

	var fish := fish_scene.instantiate() as Node3D
	for child in fish.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	for child in fish.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var start := Vector3(hole.position.x, FISH_Y, hole.position.z)
	var end_x: float
	var z_plane_time: float
	if player_on_hole_side:
		end_x = side * FISH_SHORT_LAND_X
		z_plane_time = FISH_SHORT_Z_PLANE_TIME
	else:
		end_x = -side * FISH_LONG_LAND_X
		z_plane_time = FISH_LONG_Z_PLANE_TIME
	var end := Vector3(end_x, FISH_Y, target.position.z)

	fish.position = start
	fish.scale = Vector3.ONE * FISH_SCALE
	fish.rotation.y = FISH_ROTATION_Y
	add_child(fish)
	_active_fish.append({
		"node": fish,
		"start": start,
		"end": end,
		"t": 0.0,
		"z_plane_time": z_plane_time,
	})

func _update_active_fish(delta: float, _fwd: float) -> void:
	for i in range(_active_fish.size() - 1, -1, -1):
		var entry := _active_fish[i]
		var fish := entry["node"] as Node3D
		if not is_instance_valid(fish):
			_active_fish.remove_at(i)
			continue

		var t: float = float(entry["t"]) + delta / FISH_DURATION
		entry["t"] = t
		var clamped_t := clampf(t, 0.0, 1.0)
		var start: Vector3 = entry["start"]
		var end: Vector3 = entry["end"]
		end.z = target.position.z
		entry["end"] = end
		var elapsed := t * FISH_DURATION
		var z_plane_time: float = entry["z_plane_time"]
		var x_frac := _fish_x_progress(clamped_t)
		var pos := start.lerp(end, x_frac)
		pos.z = _fish_z_position(start.z, end.z, elapsed, z_plane_time)
		pos.y += _fish_arc_height(clamped_t)
		fish.position = pos
		_face_fish_along_arc(fish, start, end, clamped_t, elapsed, z_plane_time)

		if _fish_touched_player(fish) or t >= 1.0:
			if _fish_touched_player(fish):
				fish_caught.emit()
				if _catch_fish_sfx and _catch_fish_sfx.stream:
					_catch_fish_sfx.play()
			fish.queue_free()
			_active_fish.remove_at(i)

func _face_fish_along_arc(fish: Node3D, start: Vector3, end: Vector3, t: float, elapsed: float, z_plane_time: float) -> void:
	var tangent := end - start
	tangent.x *= _fish_x_tangent(t)
	tangent.z *= _fish_z_tangent(elapsed, z_plane_time)
	tangent.y = _fish_arc_tangent_y(t)
	if tangent.length_squared() > 0.001:
		fish.look_at(fish.global_position + tangent.normalized(), Vector3.UP)
		fish.rotate_y(FISH_ROTATION_Y)

func _fish_x_progress(t: float) -> float:
	if t <= FISH_ARC_PEAK_T:
		return FISH_XZ_AT_PEAK * pow(t / FISH_ARC_PEAK_T, FISH_ASCENT_X_EXP)
	var descent_t := (t - FISH_ARC_PEAK_T) / (1.0 - FISH_ARC_PEAK_T)
	return FISH_XZ_AT_PEAK + (1.0 - FISH_XZ_AT_PEAK) * pow(descent_t, FISH_DESCENT_SPEED_EXP)

func _fish_x_tangent(t: float) -> float:
	if t <= FISH_ARC_PEAK_T:
		var ascent_t := maxf(t / FISH_ARC_PEAK_T, 0.001)
		return FISH_XZ_AT_PEAK * FISH_ASCENT_X_EXP * pow(ascent_t, FISH_ASCENT_X_EXP - 1.0) / FISH_ARC_PEAK_T
	var descent_t := maxf((t - FISH_ARC_PEAK_T) / (1.0 - FISH_ARC_PEAK_T), 0.001)
	return (1.0 - FISH_XZ_AT_PEAK) * FISH_DESCENT_SPEED_EXP * pow(descent_t, FISH_DESCENT_SPEED_EXP - 1.0) / (1.0 - FISH_ARC_PEAK_T)

func _fish_z_position(start_z: float, target_z: float, elapsed: float, z_plane_time: float) -> float:
	if elapsed >= z_plane_time:
		return target_z
	var z_t := smoothstep(0.0, 1.0, elapsed / z_plane_time)
	return lerpf(start_z, target_z, z_t)

func _fish_z_tangent(elapsed: float, z_plane_time: float) -> float:
	if elapsed >= z_plane_time:
		return 0.0
	var t := clampf(elapsed / z_plane_time, 0.0, 1.0)
	return (6.0 * t * (1.0 - t)) / z_plane_time

func _fish_arc_height(t: float) -> float:
	if t <= FISH_ARC_PEAK_T:
		return sin((t / FISH_ARC_PEAK_T) * PI * 0.5) * FISH_ARC_HEIGHT
	return sin(((1.0 - t) / (1.0 - FISH_ARC_PEAK_T)) * PI * 0.5) * FISH_ARC_HEIGHT

func _fish_arc_tangent_y(t: float) -> float:
	if t <= FISH_ARC_PEAK_T:
		return cos((t / FISH_ARC_PEAK_T) * PI * 0.5) * FISH_ARC_HEIGHT / FISH_ARC_PEAK_T
	return -cos(((1.0 - t) / (1.0 - FISH_ARC_PEAK_T)) * PI * 0.5) * FISH_ARC_HEIGHT / (1.0 - FISH_ARC_PEAK_T)

func _fish_touched_player(fish: Node3D) -> bool:
	if not target:
		return false
	var player_center: Vector3 = target.global_position + Vector3(0.0, 0.8, 0.0)
	return fish.global_position.distance_to(player_center) <= FISH_COLLISION_RADIUS
