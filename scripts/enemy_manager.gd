extends Node3D

const SPAWN_INTERVAL: float = 3.0 * 30.0
const SPAWN_Z: float = -5.0 * 30.0
const DESPAWN_Z: float = 18.0
const LANE_LIMIT: float = 4.0
const ENEMY_SPEED: float = 6.0
const EAGLE_SPAWN_INTERVAL: float = 10.0 * 30.0
const EAGLE_SPEED: float = 6.0
const EAGLE_SCALE: float = 1.0
const EAGLE_ANIMATION: StringName = &"Fly"
const EAGLE_LOOP_CENTER_Y: float = 4.25
const EAGLE_LOOP_RADIUS_X: float = 3.6
const EAGLE_LOOP_RADIUS_Y: float = 2.05
const EAGLE_LOOP_ANGULAR_SPEED: float = 1.25
const EAGLE_LOOP_START_ANGLE: float = PI * 0.5
const BOUNCE_HEIGHT: float = 1.55
const GROUND_DIP: float    = 0.35
const BOUNCE_FREQ: float = 4.0
const MAX_SQUISH_V: float = 0.45
const MAX_SQUISH_H: float = 0.30
const LAUNCH_GRAVITY: float = -20.0
const HIT_HALF_X: float = 1.5
const HIT_HALF_Y: float = 1.5
const HIT_HALF_Z: float = 1.5

const ENEMY_KILLED_SFX_PATH: String = "res://sound/sfx/enemy_killed.wav"

var target
var ground_manager
var blob_scene: PackedScene
var eagle_scene: PackedScene
var _enemy_killed_sfx: AudioStreamPlayer

var _next_spawn_dist: float = SPAWN_INTERVAL
var _next_eagle_spawn_dist: float = EAGLE_SPAWN_INTERVAL
var _active: Array[Node3D] = []
var _active_eagles: Array[Node3D] = []
var _time: float = 0.0

func _ready() -> void:
	add_to_group("enemy_manager")
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	blob_scene = load("res://assets/enemy_blob.blend") as PackedScene
	if not blob_scene:
		push_warning("EnemyManager: no se pudo cargar enemy_blob.blend")
	eagle_scene = load("res://assets/eagle.blend") as PackedScene
	if not eagle_scene:
		push_warning("EnemyManager: no se pudo cargar eagle.blend")
	_enemy_killed_sfx = AudioStreamPlayer.new()
	_enemy_killed_sfx.stream = load(ENEMY_KILLED_SFX_PATH) as AudioStream
	_enemy_killed_sfx.volume_db = 0.0
	add_child(_enemy_killed_sfx)

func _process(delta: float) -> void:
	if not target or not ground_manager:
		return
	_time += delta
	var fwd: float = target.forward_speed
	var dist: float = ground_manager.total_distance

	if blob_scene and dist >= _next_spawn_dist:
		_spawn_blob()
		_next_spawn_dist += SPAWN_INTERVAL
	if eagle_scene and dist >= _next_eagle_spawn_dist:
		_spawn_eagle()
		_next_eagle_spawn_dist += EAGLE_SPAWN_INTERVAL

	for i in range(_active.size() - 1, -1, -1):
		var blob: Node3D = _active[i]

		if blob.has_meta("launched"):
			var vy: float = blob.get_meta("launch_vy") + LAUNCH_GRAVITY * delta
			blob.set_meta("launch_vy", vy)
			blob.position.y += vy * delta
			blob.position.x += float(blob.get_meta("launch_vx")) * delta
			blob.position.z += fwd * delta
			if blob.position.y < -5.0 or blob.position.z > DESPAWN_Z:
				blob.queue_free()
				_active.remove_at(i)
			continue

		blob.position.z += (fwd + ENEMY_SPEED) * delta
		blob.position.x = _blob_base_x(blob) + ground_manager.road_x_at(maxf(-blob.position.z, 0.0))
		var phase: float = blob.get_meta("phase")
		var raw_angle: float = BOUNCE_FREQ * (_time + phase)
		blob.position.y = BOUNCE_HEIGHT * abs(sin(raw_angle)) - GROUND_DIP
		var t_b: float = fmod(raw_angle, PI) / PI
		var sv: float = MAX_SQUISH_V * maxf(0.0, cos(TAU * t_b))
		var sh: float = MAX_SQUISH_H * maxf(0.0, -cos(TAU * t_b))
		var mesh_node: Node3D = blob.get_meta("mesh_node")
		var base_scale: Vector3 = blob.get_meta("base_scale")
		mesh_node.scale = Vector3(
			base_scale.x * (1.0 + sv * 0.6 - sh * 0.4),
			base_scale.y * (1.0 - sv       + sh * 0.5),
			base_scale.z * (1.0 + sv * 0.6 - sh * 0.4)
		)
		if blob.has_meta("eye_mat"):
			var eye_t: float = 0.5 + 0.5 * sin(TAU * (_time + phase) / 2.0)
			var eye_mat := blob.get_meta("eye_mat") as StandardMaterial3D
			eye_mat.emission = Color(1.0, eye_t * 0.25, 0.0)
			eye_mat.emission_energy_multiplier = lerp(1.5, 6.0, eye_t)
		if blob.position.z > DESPAWN_Z:
			blob.queue_free()
			_active.remove_at(i)

	for i in range(_active_eagles.size() - 1, -1, -1):
		var eagle: Node3D = _active_eagles[i]
		var progress: float = float(eagle.get_meta("loop_progress")) + EAGLE_LOOP_ANGULAR_SPEED * delta
		var angle: float = (
			float(eagle.get_meta("loop_start_angle"))
			+ float(eagle.get_meta("loop_dir")) * progress
		)
		eagle.set_meta("loop_progress", progress)
		eagle.position.x = (
			_blob_base_x(eagle)
			+ cos(angle) * EAGLE_LOOP_RADIUS_X
			+ ground_manager.road_x_at(0.0)
		)
		eagle.position.y = EAGLE_LOOP_CENTER_Y + sin(angle) * EAGLE_LOOP_RADIUS_Y
		eagle.position.z = target.position.z
		if progress >= TAU:
			eagle.queue_free()
			_active_eagles.remove_at(i)

func check_shot_hit(shot_pos: Vector3) -> bool:
	for i in range(_active.size() - 1, -1, -1):
		var blob: Node3D = _active[i]
		if blob.has_meta("launched"):
			continue
		var check_node := blob.get_meta("mesh_node") as Node3D if blob.has_meta("mesh_node") else blob
		var diff := check_node.global_position - shot_pos
		if absf(diff.x) < HIT_HALF_X and absf(diff.y) < HIT_HALF_Y and absf(diff.z) < HIT_HALF_Z:
			_launch_blob(blob)
			return true
	return false

func check_player_power_hit(player_pos: Vector3) -> bool:
	var hit := false
	for i in range(_active.size() - 1, -1, -1):
		var blob: Node3D = _active[i]
		if blob.has_meta("launched"):
			continue
		var check_node := blob.get_meta("mesh_node") as Node3D if blob.has_meta("mesh_node") else blob
		var diff := check_node.global_position - player_pos
		if absf(diff.x) < HIT_HALF_X and absf(diff.y) < HIT_HALF_Y and absf(diff.z) < HIT_HALF_Z:
			_launch_blob(blob)
			hit = true
	return hit

func _launch_blob(blob: Node3D) -> void:
	blob.set_meta("launched", true)
	var dir := 1.0 if randf() > 0.5 else -1.0
	blob.set_meta("launch_vx", (dir * randf_range(6.0, 12.0))+5.0)
	blob.set_meta("launch_vy", 10.0)
	if _enemy_killed_sfx and _enemy_killed_sfx.stream:
		_enemy_killed_sfx.play()

func _spawn_blob() -> void:
	var blob := blob_scene.instantiate() as Node3D
	_strip_import_helpers(blob)
	var rx := randf_range(-LANE_LIMIT, LANE_LIMIT)
	blob.position = Vector3(rx + ground_manager.road_x_at(maxf(-SPAWN_Z, 0.0)), 0.0, SPAWN_Z)
	blob.set_meta("base_x", rx)
	blob.set_meta("phase", randf() * TAU)
	blob.scale *= 0.75
	var meshes := blob.find_children("*", "MeshInstance3D", true, false)
	var mesh_node: Node3D = meshes[0] if meshes.size() > 0 else blob
	blob.set_meta("mesh_node", mesh_node)
	blob.set_meta("base_scale", mesh_node.scale)
	_apply_emissive_eyes(blob, meshes)
	add_child(blob)
	_active.append(blob)

func _spawn_eagle() -> void:
	var eagle := eagle_scene.instantiate() as Node3D
	_strip_import_helpers(eagle)
	var rx := randf_range(-LANE_LIMIT * 0.35, LANE_LIMIT * 0.35)
	var start_angle := EAGLE_LOOP_START_ANGLE + randf_range(-0.25, 0.25)
	var dir := 1.0 if randf() > 0.5 else -1.0
	eagle.position = Vector3(
		rx + cos(start_angle) * EAGLE_LOOP_RADIUS_X + ground_manager.road_x_at(0.0),
		EAGLE_LOOP_CENTER_Y + sin(start_angle) * EAGLE_LOOP_RADIUS_Y,
		target.position.z
	)
	eagle.set_meta("base_x", rx)
	eagle.set_meta("loop_start_angle", start_angle)
	eagle.set_meta("loop_progress", 0.0)
	eagle.set_meta("loop_dir", dir)
	eagle.scale = Vector3.ONE * EAGLE_SCALE
	_play_eagle_fly(eagle)
	add_child(eagle)
	_active_eagles.append(eagle)

func _strip_import_helpers(node: Node) -> void:
	for child in node.find_children("*", "", true, false):
		if child is Camera3D or child is Light3D:
			child.queue_free()

func _play_eagle_fly(eagle: Node3D) -> void:
	var player := eagle.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not player or not player.has_animation(EAGLE_ANIMATION):
		return
	var animation := player.get_animation(EAGLE_ANIMATION)
	if animation:
		animation.loop_mode = Animation.LOOP_LINEAR
	player.play(EAGLE_ANIMATION)

func _apply_emissive_eyes(blob: Node3D, meshes: Array) -> void:
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.0, 0.0)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.0, 0.0)
	eye_mat.emission_energy_multiplier = 3.0
	for child in meshes:
		var mi := child as MeshInstance3D
		if mi and mi.mesh and mi.mesh.get_surface_count() > 1:
			mi.set_surface_override_material(1, eye_mat)
	blob.set_meta("eye_mat", eye_mat)

func _blob_base_x(blob: Node3D) -> float:
	if blob.has_meta("base_x"):
		return blob.get_meta("base_x")
	return 0.0
