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
const CLOUD_SPAWN_INTERVAL: float = 6.0 * 30.0
const CLOUD_EDGE_X: float = 7.0
const CLOUD_DESPAWN_X: float = 7.4
const CLOUD_Y: float = 4.5
const CLOUD_Z_OFFSET: float = -1.0
const CLOUD_SPEED_X: float = 2.0
const CLOUD_EXIT_SPEED_X: float = 2.0
const CLOUD_KILLED_EXIT_SPEED_X: float = 10.0
const CLOUD_KILLED_EXIT_SPEED_Y: float = 7.0
const CLOUD_SHOOT_DELAY: float = 1.0
const CLOUD_SCALE: float = 1.0
const CLOUD_BREATHING_ANIMATION: StringName = &"breathing"
const THUNDER_SPEED: float = 5.4
const THUNDER_SCALE: float = 1.7
const THUNDER_SPAWN_OFFSET: Vector3 = Vector3(0.0, -0.75, 0.0)
const THUNDER_TARGET_OFFSET: Vector3 = Vector3(0.0, 0.8, 0.0)
const THUNDER_DESPAWN_Y: float = -3.0
const THUNDER_MAX_LIFE: float = 4.0
const THUNDER_HIT_RADIUS: float = 0.9
const PROJECTILE_KILLED_EXIT_SPEED_X: float = 10.0
const PROJECTILE_KILLED_EXIT_SPEED_Y: float = 10.0
const PROJECTILE_KILLED_DESPAWN_X: float = 8.0
const AIR_KILLED_DESPAWN_Y: float = -3.0
const BOUNCE_HEIGHT: float = 1.55
const GROUND_DIP: float    = 0.35
const BOUNCE_FREQ: float = 4.0
const MAX_SQUISH_V: float = 0.45
const MAX_SQUISH_H: float = 0.30
const LAUNCH_GRAVITY: float = -20.0
const HIT_HALF_X: float = 1.5
const HIT_HALF_Y: float = 1.5
const HIT_HALF_Z: float = 1.5
const EAGLE_HIT_RADIUS: float = 1.35

const ENEMY_KILLED_SFX_PATH: String = "res://sound/sfx/enemy_killed.wav"

var target
var ground_manager
var game_state_manager
var blob_scene: PackedScene
var eagle_scene: PackedScene
var cloud_scene: PackedScene
var thunder_scene: PackedScene
var _enemy_killed_sfx: AudioStreamPlayer

var _next_spawn_dist: float = SPAWN_INTERVAL
var _next_eagle_spawn_dist: float = EAGLE_SPAWN_INTERVAL
var _next_cloud_spawn_dist: float = CLOUD_SPAWN_INTERVAL
var _active: Array[Node3D] = []
var _active_eagles: Array[Node3D] = []
var _active_clouds: Array[Dictionary] = []
var _active_thunders: Array[Dictionary] = []
var _time: float = 0.0
var _stage_end_active: bool = false

func _ready() -> void:
	add_to_group("enemy_manager")
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	game_state_manager = get_tree().get_first_node_in_group("game_state_manager")
	blob_scene = load("res://assets/enemy_blob.blend") as PackedScene
	if not blob_scene:
		push_warning("EnemyManager: no se pudo cargar enemy_blob.blend")
	eagle_scene = load("res://assets/eagle.blend") as PackedScene
	if not eagle_scene:
		push_warning("EnemyManager: no se pudo cargar eagle.blend")
	cloud_scene = load("res://assets/enemy_cloud.blend") as PackedScene
	if not cloud_scene:
		push_warning("EnemyManager: no se pudo cargar enemy_cloud.blend")
	thunder_scene = load("res://assets/enemy_cloud_thunder.blend") as PackedScene
	if not thunder_scene:
		push_warning("EnemyManager: no se pudo cargar enemy_cloud_thunder.blend")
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

	if not _stage_end_active and blob_scene and dist >= _next_spawn_dist:
		_spawn_blob()
		_next_spawn_dist += SPAWN_INTERVAL
	if not _stage_end_active and eagle_scene and dist >= _next_eagle_spawn_dist:
		_spawn_eagle()
		_next_eagle_spawn_dist += EAGLE_SPAWN_INTERVAL
	if not _stage_end_active and cloud_scene and dist >= _next_cloud_spawn_dist:
		_spawn_cloud()
		_next_cloud_spawn_dist += CLOUD_SPAWN_INTERVAL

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
			continue
		if _player_hits_blob(blob):
			if _target_has_color_power():
				_launch_blob(blob)
			else:
				_request_player_death(&"blob")
			continue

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
			continue
		if eagle.global_position.distance_to(target.global_position + Vector3(0.0, 0.8, 0.0)) <= EAGLE_HIT_RADIUS:
			if _target_has_color_power():
				eagle.queue_free()
				_active_eagles.remove_at(i)
			else:
				_request_player_death(&"eagle")
			continue

	_update_active_clouds(delta)
	_update_active_thunders(delta)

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
	for i in range(_active_clouds.size() - 1, -1, -1):
		var entry: Dictionary = _active_clouds[i]
		var cloud := entry["node"] as Node3D
		if not is_instance_valid(cloud):
			_active_clouds.remove_at(i)
			continue
		var diff := cloud.global_position - shot_pos
		if absf(diff.x) < HIT_HALF_X and absf(diff.y) < HIT_HALF_Y and absf(diff.z) < HIT_HALF_Z:
			_launch_cloud(entry)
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
	for i in range(_active_thunders.size() - 1, -1, -1):
		var entry: Dictionary = _active_thunders[i]
		var thunder := entry["node"] as Node3D
		if not is_instance_valid(thunder):
			_active_thunders.remove_at(i)
			continue
		if bool(entry.get("killed", false)):
			continue
		if thunder.global_position.distance_to(player_pos) <= THUNDER_HIT_RADIUS:
			_launch_thunder(entry)
			hit = true
	return hit

func reset_stage(start_world_distance: float = 0.0) -> void:
	_stage_end_active = false
	_next_spawn_dist = _next_spawn_after(start_world_distance, SPAWN_INTERVAL)
	_next_eagle_spawn_dist = _next_spawn_after(start_world_distance, EAGLE_SPAWN_INTERVAL)
	_next_cloud_spawn_dist = _next_spawn_after(start_world_distance, CLOUD_SPAWN_INTERVAL)
	_clear_nodes(_active)
	_clear_nodes(_active_eagles)
	_clear_dict_nodes(_active_clouds)
	_clear_dict_nodes(_active_thunders)

func set_stage_end_active(active: bool) -> void:
	if _stage_end_active == active:
		return
	_stage_end_active = active
	if not active:
		return
	for entry in _active_clouds:
		var cloud := entry["node"] as Node3D
		if not is_instance_valid(cloud):
			continue
		entry["state"] = "exit"
		entry["dir_x"] = _farther_screen_edge_direction(cloud.position.x)

func _clear_nodes(nodes: Array) -> void:
	for node in nodes:
		if is_instance_valid(node):
			node.queue_free()
	nodes.clear()

func _clear_dict_nodes(entries: Array[Dictionary]) -> void:
	for entry in entries:
		var node := entry["node"] as Node3D
		if is_instance_valid(node):
			node.queue_free()
	entries.clear()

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

func _spawn_cloud() -> void:
	if not target:
		return
	var cloud := cloud_scene.instantiate() as Node3D
	_strip_import_helpers(cloud)
	for child in cloud.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var target_x: float = target.position.x
	var spawn_x: float = CLOUD_EDGE_X if target_x < 0.0 else -CLOUD_EDGE_X
	cloud.position = Vector3(spawn_x, CLOUD_Y, target.position.z + CLOUD_Z_OFFSET)
	cloud.scale = Vector3.ONE * CLOUD_SCALE
	add_child(cloud)
	_play_looping_animation(cloud, CLOUD_BREATHING_ANIMATION)
	_active_clouds.append({
		"node": cloud,
		"state": "move",
		"target_x": target_x,
		"dir_x": signf(target_x - spawn_x),
		"wait": 0.0,
		"fired": false,
	})

func _update_active_clouds(delta: float) -> void:
	if not target:
		return
	for i in range(_active_clouds.size() - 1, -1, -1):
		var entry: Dictionary = _active_clouds[i]
		var cloud := entry["node"] as Node3D
		if not is_instance_valid(cloud):
			_active_clouds.remove_at(i)
			continue
		var state := str(entry["state"])
		if state == "killed":
			cloud.position.x += float(entry["killed_vx"]) * delta
			cloud.position.y += float(entry["killed_vy"]) * delta
			cloud.position.z = target.position.z + CLOUD_Z_OFFSET
			if absf(cloud.position.x) >= CLOUD_DESPAWN_X or cloud.position.y <= AIR_KILLED_DESPAWN_Y:
				cloud.queue_free()
				_active_clouds.remove_at(i)
			continue
		cloud.position.y = CLOUD_Y
		cloud.position.z = target.position.z + CLOUD_Z_OFFSET
		if state == "move":
			var target_x := float(entry["target_x"])
			cloud.position.x = move_toward(cloud.position.x, target_x, CLOUD_SPEED_X * delta)
			if absf(cloud.position.x - target_x) <= 0.01:
				cloud.position.x = target_x
				entry["state"] = "wait"
				entry["wait"] = 0.0
		elif state == "exit":
			cloud.position.x += float(entry["dir_x"]) * CLOUD_EXIT_SPEED_X * delta
			if absf(cloud.position.x) >= CLOUD_DESPAWN_X:
				cloud.queue_free()
				_active_clouds.remove_at(i)
		else:
			entry["wait"] = float(entry["wait"]) + delta
			if not bool(entry["fired"]) and float(entry["wait"]) >= CLOUD_SHOOT_DELAY:
				entry["fired"] = true
				if not _stage_end_active:
					_spawn_thunder_from_cloud(cloud)
				entry["state"] = "exit"

func _spawn_thunder_from_cloud(cloud: Node3D) -> void:
	if not thunder_scene or not target:
		return
	var thunder := thunder_scene.instantiate() as Node3D
	_strip_import_helpers(thunder)
	for child in thunder.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(thunder)
	thunder.global_position = cloud.global_position + THUNDER_SPAWN_OFFSET
	thunder.scale = Vector3.ONE * THUNDER_SCALE
	var aim: Vector3 = target.global_position + THUNDER_TARGET_OFFSET
	var dir: Vector3 = (aim - thunder.global_position).normalized()
	if dir.length_squared() == 0.0:
		dir = Vector3.DOWN
	_active_thunders.append({
		"node": thunder,
		"velocity": dir * THUNDER_SPEED,
		"life": 0.0,
	})

func _update_active_thunders(delta: float) -> void:
	if not target:
		return
	for i in range(_active_thunders.size() - 1, -1, -1):
		var entry: Dictionary = _active_thunders[i]
		var thunder := entry["node"] as Node3D
		if not is_instance_valid(thunder):
			_active_thunders.remove_at(i)
			continue
		if bool(entry.get("killed", false)):
			var vy: float = float(entry["killed_vy"]) + LAUNCH_GRAVITY * delta
			entry["killed_vy"] = vy
			thunder.global_position.x += float(entry["killed_vx"]) * delta
			thunder.global_position.y += vy * delta
			thunder.global_position.z += target.forward_speed * delta
			if absf(thunder.global_position.x) >= PROJECTILE_KILLED_DESPAWN_X or thunder.global_position.y <= AIR_KILLED_DESPAWN_Y:
				thunder.queue_free()
				_active_thunders.remove_at(i)
			continue
		var velocity := entry["velocity"] as Vector3
		entry["life"] = float(entry["life"]) + delta
		thunder.global_position += velocity * delta
		if thunder.global_position.distance_to(target.global_position + THUNDER_TARGET_OFFSET) <= THUNDER_HIT_RADIUS:
			if _target_has_color_power():
				_launch_thunder(entry)
				continue
			_request_player_death(&"thunder")
			thunder.queue_free()
			_active_thunders.remove_at(i)
			continue
		if thunder.global_position.y <= THUNDER_DESPAWN_Y or float(entry["life"]) >= THUNDER_MAX_LIFE:
			thunder.queue_free()
			_active_thunders.remove_at(i)

func _launch_cloud(entry: Dictionary) -> void:
	if str(entry.get("state", "")) == "killed":
		return
	var cloud := entry["node"] as Node3D
	if not is_instance_valid(cloud):
		return
	entry["state"] = "killed"
	entry["killed_vx"] = _farther_screen_edge_direction(cloud.position.x) * CLOUD_KILLED_EXIT_SPEED_X
	entry["killed_vy"] = -CLOUD_KILLED_EXIT_SPEED_Y
	if _enemy_killed_sfx and _enemy_killed_sfx.stream:
		_enemy_killed_sfx.play()

func _launch_thunder(entry: Dictionary) -> void:
	if bool(entry.get("killed", false)):
		return
	var thunder := entry["node"] as Node3D
	if not is_instance_valid(thunder):
		return
	entry["killed"] = true
	entry["killed_vx"] = _farther_screen_edge_direction(thunder.global_position.x) * PROJECTILE_KILLED_EXIT_SPEED_X
	entry["killed_vy"] = PROJECTILE_KILLED_EXIT_SPEED_Y
	if _enemy_killed_sfx and _enemy_killed_sfx.stream:
		_enemy_killed_sfx.play()

func _target_has_color_power() -> bool:
	if not target or not target.has_method("has_active_color_power"):
		return false
	return target.has_active_color_power()

func _request_player_death(reason: StringName) -> void:
	if game_state_manager and game_state_manager.has_method("request_player_death"):
		game_state_manager.request_player_death(reason)

func _player_hits_blob(blob: Node3D) -> bool:
	var check_node := blob.get_meta("mesh_node") as Node3D if blob.has_meta("mesh_node") else blob
	var diff: Vector3 = check_node.global_position - (target.global_position + Vector3(0.0, 0.8, 0.0))
	return absf(diff.x) < HIT_HALF_X and absf(diff.y) < HIT_HALF_Y and absf(diff.z) < HIT_HALF_Z

func _next_spawn_after(current_distance: float, interval: float) -> float:
	var next := interval
	while next <= current_distance:
		next += interval
	return next

func _farther_screen_edge_direction(x: float) -> float:
	if is_zero_approx(x):
		return 1.0 if randf() > 0.5 else -1.0
	return -1.0 if x > 0.0 else 1.0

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

func _play_looping_animation(node: Node3D, requested_name: StringName) -> void:
	var player := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not player:
		return
	var animation_name := _find_animation_case_insensitive(player, requested_name)
	if animation_name == &"":
		return
	var animation := player.get_animation(animation_name)
	if animation:
		animation.loop_mode = Animation.LOOP_LINEAR
	player.play(animation_name)

func _find_animation_case_insensitive(player: AnimationPlayer, requested_name: StringName) -> StringName:
	if player.has_animation(requested_name):
		return requested_name
	var wanted := String(requested_name).to_lower()
	for animation_name in player.get_animation_list():
		if String(animation_name).to_lower() == wanted:
			return animation_name
	return &""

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
