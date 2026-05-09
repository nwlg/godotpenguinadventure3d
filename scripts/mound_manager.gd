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
const OBSTACLE_TRIGGER_Z: float = 0.0
const MOUND_HIT_HALF_X: float = 1.35
const FISH_HOLE_HIT_HALF_X: float = 1.35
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
const FISH_LAND_Z: float = 0.0
const FISH_SHORT_LAND_X_OFFSET: float = 1.2
const FISH_LONG_LAND_X_OFFSET: float = 1.7
const FISH_SCALE: float = 0.55
const FISH_Y: float = 0.35
const FISH_ROTATION_Y: float = 0.0
const FISH_COLLISION_RADIUS: float = 0.9
const SQUID_HOLE_INTERVAL: int = 3
const SQUID_PATH: String = "res://assets/squid.blend"
const SQUID_TOP_Y: float = 4.5
const SQUID_RISE_SPEED: float = 4.0
const SQUID_MOVE_SPEED: float = 2.0
const SQUID_Z_OFFSET: float = -1.0
const SQUID_MIN_X: float = -5.25
const SQUID_MAX_X: float = 5.25
const SQUID_SHOOT_INTERVAL: float = 5.0
const SQUID_SHOOT_DURATION: float = 3.0
const SQUID_MAX_SCREEN_TIME: float = 40.0
const SQUID_EXIT_LEFT_X: float = -7.0
const SQUID_EXIT_RIGHT_X: float = 7.0
const SQUID_EXIT_SPEED_MULTIPLIER: float = 2.0 #1.4
const SQUID_KILLED_EXIT_SPEED_X: float = 10.0
const SQUID_KILLED_EXIT_SPEED_Y: float = 7.0
const SQUID_KILLED_DESPAWN_Y: float = -3.0
const LAUNCH_GRAVITY: float = -20.0
const SQUID_SCALE: float = 1.0
const SQUID_MOVING_ANIMATION: StringName = &"moving"
const SQUID_SHOOTING_ANIMATION: StringName = &"shooting"
const SQUID_HIT_HALF_X: float = 1.5
const SQUID_HIT_HALF_Y: float = 1.5
const SQUID_HIT_HALF_Z: float = 1.5
const INKDROP_PATH: String = "res://assets/inkdrop.blend"
const INKDROP_SPEED: float = 5.4
const INKDROP_SCALE: float = 1.0
const INKDROP_ROTATION_DEGREES: Vector3 = Vector3(0.0, 90.0, 0.0)
const INKDROP_SPAWN_OFFSET: Vector3 = Vector3(0.0, -0.75, 0.0)
const INKDROP_TARGET_OFFSET: Vector3 = Vector3(0.0, 0.8, 0.0)
const INKDROP_DESPAWN_Y: float = -3.0
const INKDROP_MAX_LIFE: float = 4.0
const INKDROP_HIT_RADIUS: float = 0.9
const PROJECTILE_KILLED_EXIT_SPEED_X: float = 10.0
const PROJECTILE_KILLED_EXIT_SPEED_Y: float = 10.0
const PROJECTILE_KILLED_DESPAWN_X: float = 8.0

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
const ENEMY_KILLED_SFX_PATH: String = "res://sound/sfx/enemy_killed.wav"

var target
var ground_manager
var trench_manager
var mound_scene: PackedScene
var fish_hole_scene: PackedScene
var fish_scene: PackedScene
var squid_scene: PackedScene
var inkdrop_scene: PackedScene
var _catch_fish_sfx: AudioStreamPlayer
var _enemy_killed_sfx: AudioStreamPlayer

# Primer mound: un tile después de la primera trench
var _next_mound_dist: float = TRENCH_INTERVAL + TILE_LENGTH
var _cycle: int = 0

var _active: Array[Node3D] = []
var _base_x: Array[float] = []
var _active_fish: Array[Dictionary] = []
var _fish_holes_spawned: int = 0
var _active_squids: Array[Dictionary] = []
var _active_inkdrops: Array[Dictionary] = []
var _stage_end_active: bool = false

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
	squid_scene = load(SQUID_PATH) as PackedScene
	if not squid_scene:
		push_warning("MoundManager: no se pudo cargar squid.blend")
	inkdrop_scene = load(INKDROP_PATH) as PackedScene
	if not inkdrop_scene:
		push_warning("MoundManager: no se pudo cargar inkdrop.blend")
	_catch_fish_sfx = AudioStreamPlayer.new()
	_catch_fish_sfx.stream = load(CATCH_FISH_SFX_PATH) as AudioStream
	_catch_fish_sfx.volume_db = 0.0
	add_child(_catch_fish_sfx)
	_enemy_killed_sfx = AudioStreamPlayer.new()
	_enemy_killed_sfx.stream = load(ENEMY_KILLED_SFX_PATH) as AudioStream
	_enemy_killed_sfx.volume_db = 0.0
	add_child(_enemy_killed_sfx)

func _process(delta: float) -> void:
	if not target or not ground_manager:
		return
	var fwd: float = target.forward_speed
	var dist: float = ground_manager.total_distance

	if not _stage_end_active and dist >= _next_mound_dist:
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
		_check_obstacle_collision(m)
		if m.position.z > DESPAWN_Z:
			m.queue_free()
			_active.remove_at(i)
			_base_x.remove_at(i)

	_update_active_fish(delta, fwd)
	_update_active_squids(delta)
	_update_active_inkdrops(delta)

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
		_fish_holes_spawned += 1
		if _fish_holes_spawned % SQUID_HOLE_INTERVAL == 0:
			_spawn_squid_from_hole(m)
	m.set_meta("prop", prop)
	m.set_meta("side", side)
	m.set_meta("prev_z", m.position.z)
	m.set_meta("collision_prev_z", m.position.z)
	m.set_meta("collision_triggered", false)
	m.set_meta("fish_fired", false)
	add_child(m)
	_active.append(m)
	_base_x.append(base_x)

func _spawn_squid_from_hole(hole: Node3D) -> void:
	if not squid_scene or not target:
		return
	var squid := squid_scene.instantiate() as Node3D
	_strip_helpers_from(squid)
	for child in squid.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	squid.position = Vector3(hole.position.x, hole.position.y, target.position.z + SQUID_Z_OFFSET)
	squid.scale = Vector3.ONE * SQUID_SCALE
	add_child(squid)
	var player := squid.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_play_squid_animation(player, SQUID_MOVING_ANIMATION)
	var move_direction := -1.0
	if squid.position.x <= 0.0:
		move_direction = 1.0
	_active_squids.append({
		"node": squid,
		"player": player,
		"state": "rise",
		"life": 0.0,
		"move_time": 0.0,
		"shoot_time": 0.0,
		"leaving": false,
		"move_direction": move_direction,
		"exit_direction": move_direction,
	})

func _update_active_squids(delta: float) -> void:
	if not target:
		return
	for i in range(_active_squids.size() - 1, -1, -1):
		var entry := _active_squids[i]
		var squid := entry["node"] as Node3D
		if not is_instance_valid(squid):
			_active_squids.remove_at(i)
			continue

		entry["life"] = float(entry["life"]) + delta
		if bool(entry.get("killed", false)):
			squid.position.x += float(entry["killed_vx"]) * delta
			squid.position.y += float(entry["killed_vy"]) * delta
			squid.position.z = target.position.z + SQUID_Z_OFFSET
			if squid.position.x <= SQUID_EXIT_LEFT_X or squid.position.x >= SQUID_EXIT_RIGHT_X or squid.position.y <= SQUID_KILLED_DESPAWN_Y:
				squid.queue_free()
				_active_squids.remove_at(i)
			continue

		squid.position.z = target.position.z + SQUID_Z_OFFSET
		if bool(entry["leaving"]):
			var exit_direction := float(entry["exit_direction"])
			squid.position.x += SQUID_MOVE_SPEED * SQUID_EXIT_SPEED_MULTIPLIER * exit_direction * delta
			_play_squid_animation(entry["player"] as AnimationPlayer, SQUID_MOVING_ANIMATION)
			if squid.position.x <= SQUID_EXIT_LEFT_X or squid.position.x >= SQUID_EXIT_RIGHT_X:
				squid.queue_free()
				_active_squids.remove_at(i)
			continue

		if float(entry["life"]) >= SQUID_MAX_SCREEN_TIME:
			entry["leaving"] = true
			entry["exit_direction"] = -1.0 if squid.position.x < 0.0 else 1.0
			continue

		var state := str(entry["state"])
		if state == "rise":
			squid.position.y = move_toward(squid.position.y, SQUID_TOP_Y, SQUID_RISE_SPEED * delta)
			_play_squid_animation(entry["player"] as AnimationPlayer, SQUID_MOVING_ANIMATION)
			if absf(squid.position.y - SQUID_TOP_Y) <= 0.01:
				squid.position.y = SQUID_TOP_Y
				entry["state"] = "move"
				entry["move_time"] = 0.0
		elif state == "shoot":
			entry["shoot_time"] = float(entry["shoot_time"]) + delta
			_play_squid_animation(entry["player"] as AnimationPlayer, SQUID_SHOOTING_ANIMATION)
			if float(entry["shoot_time"]) >= SQUID_SHOOT_DURATION:
				if not _stage_end_active:
					_spawn_inkdrop_from_squid(squid)
				entry["state"] = "move"
				entry["move_time"] = 0.0
		else:
			var move_direction := float(entry["move_direction"])
			squid.position.x += SQUID_MOVE_SPEED * move_direction * delta
			if squid.position.x <= SQUID_MIN_X:
				squid.position.x = SQUID_MIN_X
				entry["move_direction"] = 1.0
			elif squid.position.x >= SQUID_MAX_X:
				squid.position.x = SQUID_MAX_X
				entry["move_direction"] = -1.0
			entry["move_time"] = float(entry["move_time"]) + delta
			_play_squid_animation(entry["player"] as AnimationPlayer, SQUID_MOVING_ANIMATION)
			if not _stage_end_active and float(entry["move_time"]) >= SQUID_SHOOT_INTERVAL:
				entry["state"] = "shoot"
				entry["shoot_time"] = 0.0

func reset_stage(start_world_distance: float = 0.0) -> void:
	_stage_end_active = false
	var first_spawn := TRENCH_INTERVAL + TILE_LENGTH
	_next_mound_dist = _next_spawn_after(start_world_distance, TRENCH_INTERVAL, first_spawn)
	_cycle = int(floor((_next_mound_dist - first_spawn) / TRENCH_INTERVAL)) % SPAWN_SEQUENCE.size()
	_fish_holes_spawned = 0
	_clear_nodes(_active)
	_base_x.clear()
	_clear_dict_nodes(_active_fish)
	_clear_dict_nodes(_active_squids)
	_clear_dict_nodes(_active_inkdrops)

func set_stage_end_active(active: bool) -> void:
	if _stage_end_active == active:
		return
	_stage_end_active = active
	if not active:
		return
	for entry in _active_squids:
		var squid := entry["node"] as Node3D
		if not is_instance_valid(squid):
			continue
		entry["killed"] = false
		entry["leaving"] = true
		entry["exit_direction"] = _farther_screen_edge_direction(squid.position.x)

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

func _next_spawn_after(current_distance: float, interval: float, first_spawn: float) -> float:
	var next := first_spawn
	while next <= current_distance:
		next += interval
	return next

func check_shot_hit(shot_pos: Vector3) -> bool:
	for i in range(_active_squids.size() - 1, -1, -1):
		var entry: Dictionary = _active_squids[i]
		if bool(entry.get("killed", false)):
			continue
		var squid := entry["node"] as Node3D
		if not is_instance_valid(squid):
			_active_squids.remove_at(i)
			continue
		var diff := squid.global_position - shot_pos
		if absf(diff.x) < SQUID_HIT_HALF_X and absf(diff.y) < SQUID_HIT_HALF_Y and absf(diff.z) < SQUID_HIT_HALF_Z:
			_launch_squid(entry)
			return true
	return false

func check_player_power_hit(player_pos: Vector3) -> bool:
	var hit := false
	for i in range(_active_squids.size() - 1, -1, -1):
		var entry: Dictionary = _active_squids[i]
		if bool(entry.get("killed", false)):
			continue
		var squid := entry["node"] as Node3D
		if not is_instance_valid(squid):
			_active_squids.remove_at(i)
			continue
		var diff := squid.global_position - player_pos
		if absf(diff.x) < SQUID_HIT_HALF_X and absf(diff.y) < SQUID_HIT_HALF_Y and absf(diff.z) < SQUID_HIT_HALF_Z:
			_launch_squid(entry)
			hit = true
	for i in range(_active_inkdrops.size() - 1, -1, -1):
		var entry: Dictionary = _active_inkdrops[i]
		var inkdrop := entry["node"] as Node3D
		if not is_instance_valid(inkdrop):
			_active_inkdrops.remove_at(i)
			continue
		if bool(entry.get("killed", false)):
			continue
		if inkdrop.global_position.distance_to(player_pos) <= INKDROP_HIT_RADIUS:
			_launch_inkdrop(entry)
			hit = true
	return hit

func _launch_squid(entry: Dictionary) -> void:
	var squid := entry["node"] as Node3D
	if not is_instance_valid(squid):
		return
	entry["killed"] = true
	entry["leaving"] = false
	entry["killed_vx"] = _farther_screen_edge_direction(squid.position.x) * SQUID_KILLED_EXIT_SPEED_X
	entry["killed_vy"] = -SQUID_KILLED_EXIT_SPEED_Y
	if _enemy_killed_sfx and _enemy_killed_sfx.stream:
		_enemy_killed_sfx.play()

func _spawn_inkdrop_from_squid(squid: Node3D) -> void:
	if not inkdrop_scene or not target or not is_instance_valid(squid):
		return
	var inkdrop := inkdrop_scene.instantiate() as Node3D
	_strip_helpers_from(inkdrop)
	for child in inkdrop.find_children("*", "MeshInstance3D", true, false):
		_enable_mesh_shadows(child as MeshInstance3D)
	add_child(inkdrop)
	inkdrop.global_position = squid.global_position + INKDROP_SPAWN_OFFSET
	inkdrop.scale = Vector3.ONE * INKDROP_SCALE
	inkdrop.rotation_degrees = INKDROP_ROTATION_DEGREES
	var aim: Vector3 = target.global_position + INKDROP_TARGET_OFFSET
	var dir: Vector3 = (aim - inkdrop.global_position).normalized()
	if dir.length_squared() == 0.0:
		dir = Vector3.DOWN
	_active_inkdrops.append({
		"node": inkdrop,
		"velocity": dir * INKDROP_SPEED,
		"life": 0.0,
	})

func _update_active_inkdrops(delta: float) -> void:
	if not target:
		return
	for i in range(_active_inkdrops.size() - 1, -1, -1):
		var entry: Dictionary = _active_inkdrops[i]
		var inkdrop := entry["node"] as Node3D
		if not is_instance_valid(inkdrop):
			_active_inkdrops.remove_at(i)
			continue
		if bool(entry.get("killed", false)):
			var vy: float = float(entry["killed_vy"]) + LAUNCH_GRAVITY * delta
			entry["killed_vy"] = vy
			inkdrop.global_position.x += float(entry["killed_vx"]) * delta
			inkdrop.global_position.y += vy * delta
			inkdrop.global_position.z += target.forward_speed * delta
			if absf(inkdrop.global_position.x) >= PROJECTILE_KILLED_DESPAWN_X or inkdrop.global_position.y <= INKDROP_DESPAWN_Y:
				inkdrop.queue_free()
				_active_inkdrops.remove_at(i)
			continue
		var velocity := entry["velocity"] as Vector3
		entry["life"] = float(entry["life"]) + delta
		inkdrop.global_position += velocity * delta
		if inkdrop.global_position.distance_to(target.global_position + INKDROP_TARGET_OFFSET) <= INKDROP_HIT_RADIUS:
			if _target_has_color_power():
				_launch_inkdrop(entry)
				continue
			inkdrop.queue_free()
			_active_inkdrops.remove_at(i)
			continue
		if inkdrop.global_position.y <= INKDROP_DESPAWN_Y or float(entry["life"]) >= INKDROP_MAX_LIFE:
			inkdrop.queue_free()
			_active_inkdrops.remove_at(i)

func _launch_inkdrop(entry: Dictionary) -> void:
	if bool(entry.get("killed", false)):
		return
	var inkdrop := entry["node"] as Node3D
	if not is_instance_valid(inkdrop):
		return
	entry["killed"] = true
	entry["killed_vx"] = _farther_screen_edge_direction(inkdrop.global_position.x) * PROJECTILE_KILLED_EXIT_SPEED_X
	entry["killed_vy"] = PROJECTILE_KILLED_EXIT_SPEED_Y
	if _enemy_killed_sfx and _enemy_killed_sfx.stream:
		_enemy_killed_sfx.play()

func _target_has_color_power() -> bool:
	if not target or not target.has_method("has_active_color_power"):
		return false
	return target.has_active_color_power()

func _farther_screen_edge_direction(x: float) -> float:
	if is_zero_approx(x):
		return 1.0 if randf() > 0.5 else -1.0
	return -1.0 if x > 0.0 else 1.0

func _strip_helpers_from(node: Node) -> void:
	for child in node.find_children("*", "", true, false):
		if child is Camera3D or child is Light3D:
			child.queue_free()

func _play_squid_animation(player: AnimationPlayer, requested_name: StringName) -> void:
	if not player:
		return
	var animation_name := _find_animation_case_insensitive(player, requested_name)
	if animation_name == &"":
		return
	var animation := player.get_animation(animation_name)
	if animation:
		animation.loop_mode = Animation.LOOP_LINEAR
	if player.current_animation != animation_name or not player.is_playing():
		player.play(animation_name)

func _find_animation_case_insensitive(player: AnimationPlayer, requested_name: StringName) -> StringName:
	if player.has_animation(requested_name):
		return requested_name
	var wanted := String(requested_name).to_lower()
	for animation_name in player.get_animation_list():
		if String(animation_name).to_lower() == wanted:
			return animation_name
	return &""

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
	if _stage_end_active:
		return
	var prev_z: float = hole.get_meta("prev_z", hole.position.z)
	hole.set_meta("prev_z", hole.position.z)
	if prev_z < FISH_TRIGGER_Z and hole.position.z >= FISH_TRIGGER_Z:
		hole.set_meta("fish_fired", true)
		_spawn_fish_from_hole(hole)

func _check_obstacle_collision(obstacle: Node3D) -> void:
	var prop := int(obstacle.get_meta("prop", PROP_MOUND))
	if prop != PROP_MOUND and prop != PROP_FISH_HOLE:
		return
	if obstacle.get_meta("collision_triggered", false):
		return
	var prev_z: float = obstacle.get_meta("collision_prev_z", obstacle.position.z)
	obstacle.set_meta("collision_prev_z", obstacle.position.z)
	if prev_z < OBSTACLE_TRIGGER_Z and obstacle.position.z >= OBSTACLE_TRIGGER_Z:
		var hit_half_x := MOUND_HIT_HALF_X if prop == PROP_MOUND else FISH_HOLE_HIT_HALF_X
		if absf(target.position.x - obstacle.position.x) <= hit_half_x:
			obstacle.set_meta("collision_triggered", true)
			if target.has_method("enter_stumble"):
				var side: int = int(obstacle.get_meta("side", SIDE_RIGHT))
				target.enter_stumble(-float(side))

func _spawn_fish_from_hole(hole: Node3D) -> void:
	if not fish_scene or not target:
		return

	var side: int = int(hole.get_meta("side", SIDE_RIGHT))
	var player_outside_hole: bool = (target.position.x - hole.position.x) * float(side) > 0.0

	var fish := fish_scene.instantiate() as Node3D
	for child in fish.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	for child in fish.find_children("*", "MeshInstance3D", true, false):
		_enable_mesh_shadows(child as MeshInstance3D)

	var start := Vector3(hole.position.x, FISH_Y, hole.position.z)
	var travel_dir := side if player_outside_hole else -side
	var land_offset := FISH_LONG_LAND_X_OFFSET if player_outside_hole else FISH_SHORT_LAND_X_OFFSET
	var end := Vector3(start.x + float(travel_dir) * land_offset, FISH_Y, FISH_LAND_Z)

	fish.position = start
	fish.scale = Vector3.ONE * FISH_SCALE
	fish.rotation.y = FISH_ROTATION_Y
	add_child(fish)
	_active_fish.append({
		"node": fish,
		"start": start,
		"end": end,
		"t": 0.0,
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
		var progress := smoothstep(0.0, 1.0, clamped_t)
		var pos := start.lerp(end, progress)
		pos.y += _fish_arc_height(clamped_t)
		fish.position = pos
		_face_fish_along_arc(fish, start, end, clamped_t)

		if _fish_touched_player(fish) or t >= 1.0:
			if _fish_touched_player(fish):
				fish_caught.emit()
				if _catch_fish_sfx and _catch_fish_sfx.stream:
					_catch_fish_sfx.play()
			fish.queue_free()
			_active_fish.remove_at(i)

func _enable_mesh_shadows(mesh: MeshInstance3D) -> void:
	if not mesh:
		return
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _face_fish_along_arc(fish: Node3D, start: Vector3, end: Vector3, t: float) -> void:
	var progress_tangent := 6.0 * t * (1.0 - t)
	var tangent := (end - start) * progress_tangent
	tangent.y = _fish_arc_tangent_y(t)
	if tangent.length_squared() > 0.001:
		fish.look_at(fish.global_position + tangent.normalized(), Vector3.UP)
		fish.rotate_y(FISH_ROTATION_Y)

func _fish_arc_height(t: float) -> float:
	return 4.0 * FISH_ARC_HEIGHT * t * (1.0 - t)

func _fish_arc_tangent_y(t: float) -> float:
	return 4.0 * FISH_ARC_HEIGHT * (1.0 - 2.0 * t)

func _fish_touched_player(fish: Node3D) -> bool:
	if not target:
		return false
	var player_center: Vector3 = target.global_position + Vector3(0.0, 0.8, 0.0)
	return fish.global_position.distance_to(player_center) <= FISH_COLLISION_RADIUS
