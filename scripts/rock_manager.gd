extends Node3D

const TILE_LENGTH: float = 30.0
const SPAWN_INTERVAL: float = 3.0 * TILE_LENGTH
const SPAWN_Z: float = -4.5 * TILE_LENGTH
const DESPAWN_Z: float = 15.0
const ROCK_X_OFFSET: float = 4.4
const ROCK_Y: float = 0.45
const ROCK_SCALE: float = 0.65
const SIDE_BLOCK_Z_MARGIN: float = TILE_LENGTH * 1.0
const HIT_MARGIN: Vector3 = Vector3(0.45, 0.55, 0.85)
const BREAK_ANIMATION_NAME: StringName = &"RockBreak"
const BREAK_START_TIME: float = 0.5667
const BREAK_ANIMATION_SPEED: float = 2.0
const BROKEN_TINT: Color = Color(0.32, 0.30, 0.28)
const DESTROY_SFX_PATH: String = "res://sound/sfx/destroy.wav"

const SIDE_RIGHT: int = 1
const SIDE_LEFT: int = -1
const SPAWN_SEQUENCE: Array[Array] = [
	[SIDE_RIGHT],
	[SIDE_LEFT],
	[SIDE_RIGHT, SIDE_LEFT],
]

var target
var ground_manager
var game_state_manager
var trench_manager
var rock_scene: PackedScene
var _next_spawn_dist: float = SPAWN_INTERVAL * 0.5
var _cycle: int = 0
var _active: Array[Node3D] = []
var _base_x: Array[float] = []
var _missing_break_animation_warned: bool = false
var _broken_material: StandardMaterial3D
var _destroy_sfx: AudioStreamPlayer
var _stage_end_active: bool = false

func _ready() -> void:
	add_to_group("rock_manager")
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	game_state_manager = get_tree().get_first_node_in_group("game_state_manager")
	trench_manager = get_tree().get_first_node_in_group("trench_manager")
	rock_scene = load("res://assets/rock.blend") as PackedScene
	if not rock_scene:
		push_warning("RockManager: no se pudo cargar rock.blend")
	_destroy_sfx = AudioStreamPlayer.new()
	_destroy_sfx.stream = load(DESTROY_SFX_PATH) as AudioStream
	_destroy_sfx.volume_db = 0.0
	add_child(_destroy_sfx)
	if not _destroy_sfx.stream:
		push_warning("RockManager: no se pudo cargar destroy.wav")

func _process(delta: float) -> void:
	if not target or not ground_manager or not rock_scene:
		return
	var fwd: float = target.forward_speed
	var dist: float = ground_manager.total_distance

	if not _stage_end_active and dist >= _next_spawn_dist:
		for side in SPAWN_SEQUENCE[_cycle]:
			_spawn_rock(int(side))
		_cycle = (_cycle + 1) % SPAWN_SEQUENCE.size()
		_next_spawn_dist += SPAWN_INTERVAL

	for i in range(_active.size() - 1, -1, -1):
		var rock: Node3D = _active[i]
		rock.position.z += fwd * delta
		rock.position.x = _base_x[i] + ground_manager.road_x_at(maxf(-rock.position.z, 0.0))
		_update_broken_rock_animation(rock)
		if rock.position.z > DESPAWN_Z:
			rock.queue_free()
			_active.remove_at(i)
			_base_x.remove_at(i)
			continue
		if not bool(rock.get_meta("broken", false)) and _player_hits_rock(target.global_position + Vector3(0.0, 0.8, 0.0), rock):
			if _target_has_color_power():
				_break_rock(rock)
			else:
				_request_player_death(&"rock")
			continue
	if _target_has_color_power():
		check_player_power_hit(target.global_position + Vector3(0.0, 0.8, 0.0))

func check_player_power_hit(player_pos: Vector3) -> bool:
	var hit := false
	for rock in _active:
		if not is_instance_valid(rock):
			continue
		if bool(rock.get_meta("broken", false)):
			continue
		if _player_hits_rock(player_pos, rock):
			_break_rock(rock)
			hit = true
	return hit

func _target_has_color_power() -> bool:
	if not target or not target.has_method("has_active_color_power"):
		return false
	return target.has_active_color_power()

func _request_player_death(reason: StringName) -> void:
	if game_state_manager and game_state_manager.has_method("request_player_death"):
		game_state_manager.request_player_death(reason)

func _spawn_rock(side: int) -> void:
	if _is_side_blocked(side):
		return
	var rock := rock_scene.instantiate() as Node3D
	for child in rock.find_children("*", "", true, false):
		if child is Camera3D or child is Light3D:
			child.queue_free()
	for child in rock.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var base_x := float(side) * ROCK_X_OFFSET
	rock.position = Vector3(base_x + ground_manager.road_x_at(maxf(-SPAWN_Z, 0.0)), ROCK_Y, SPAWN_Z)
	rock.scale = Vector3.ONE * ROCK_SCALE
	rock.rotation_degrees.y = randf_range(-20.0, 20.0)
	_prepare_rock_animation(rock)
	add_child(rock)
	_active.append(rock)
	_base_x.append(base_x)

func reset_stage(start_world_distance: float = 0.0) -> void:
	_stage_end_active = false
	_next_spawn_dist = _next_spawn_after(start_world_distance, SPAWN_INTERVAL, SPAWN_INTERVAL * 0.5)
	_cycle = int(floor((_next_spawn_dist - SPAWN_INTERVAL * 0.5) / SPAWN_INTERVAL)) % SPAWN_SEQUENCE.size()
	_clear_active()

func set_stage_end_active(active: bool) -> void:
	_stage_end_active = active

func _clear_active() -> void:
	for rock in _active:
		if is_instance_valid(rock):
			rock.queue_free()
	_active.clear()
	_base_x.clear()

func _next_spawn_after(current_distance: float, interval: float, first_spawn: float) -> float:
	var next := first_spawn
	while next <= current_distance:
		next += interval
	return next

func _is_side_blocked(side: int) -> bool:
	if trench_manager and trench_manager.has_method("is_side_occupied"):
		return trench_manager.is_side_occupied(side, SPAWN_Z, SIDE_BLOCK_Z_MARGIN)
	return false

func _prepare_rock_animation(rock: Node3D) -> void:
	rock.set_meta("broken", false)
	rock.set_meta("break_anim_finished", false)
	_configure_rock_intact_visuals(rock)
	var player := _rock_animation_player(rock)
	if not player:
		_warn_missing_break_animation()
		return
	_build_combined_break_animation(player)
	var animation_name := _rock_break_animation_name(player)
	if animation_name == &"":
		_warn_missing_break_animation()
		return
	var animation := player.get_animation(animation_name)
	if animation:
		animation.loop_mode = Animation.LOOP_NONE
	rock.set_meta("break_animation_player", player)
	rock.set_meta("break_animation_name", animation_name)

func _break_rock(rock: Node3D) -> void:
	rock.set_meta("broken", true)
	rock.set_meta("break_anim_finished", false)
	if _destroy_sfx and _destroy_sfx.stream:
		_destroy_sfx.play()
	var player := rock.get_meta("break_animation_player") as AnimationPlayer if rock.has_meta("break_animation_player") else null
	var animation_name := rock.get_meta("break_animation_name") as StringName if rock.has_meta("break_animation_name") else &""
	if not player or animation_name == &"":
		_apply_broken_fallback(rock)
		return
	_configure_rock_broken_visuals(rock)
	player.play(animation_name, -1.0, BREAK_ANIMATION_SPEED)
	var animation := player.get_animation(animation_name)
	if animation:
		player.seek(minf(BREAK_START_TIME, animation.length), true)

func _update_broken_rock_animation(rock: Node3D) -> void:
	if not bool(rock.get_meta("broken", false)):
		return
	if bool(rock.get_meta("break_anim_finished", false)):
		return
	var player := rock.get_meta("break_animation_player") as AnimationPlayer if rock.has_meta("break_animation_player") else null
	var animation_name := rock.get_meta("break_animation_name") as StringName if rock.has_meta("break_animation_name") else &""
	if not player or animation_name == &"":
		rock.set_meta("break_anim_finished", true)
		return
	var animation := player.get_animation(animation_name)
	if not animation:
		rock.set_meta("break_anim_finished", true)
		return
	if player.current_animation != animation_name or player.current_animation_position >= animation.length - 0.02:
		player.seek(animation.length, true)
		player.stop(true)
		rock.set_meta("break_anim_finished", true)

func _player_hits_rock(player_pos: Vector3, rock: Node3D) -> bool:
	var bounds := _rock_visual_bounds(rock)
	if bounds.size == Vector3.ZERO:
		return player_pos.distance_to(rock.global_position) < 2.0
	bounds.position -= HIT_MARGIN
	bounds.size += HIT_MARGIN * 2.0
	return bounds.has_point(player_pos)

func _rock_visual_bounds(rock: Node3D) -> AABB:
	var bounds := AABB()
	var has_bounds := false
	for child in rock.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if not mi:
			continue
		var mesh_bounds := _mesh_global_bounds(mi)
		if not has_bounds:
			bounds = mesh_bounds
			has_bounds = true
		else:
			bounds = bounds.merge(mesh_bounds)
	return bounds if has_bounds else AABB()

func _mesh_global_bounds(mesh_instance: MeshInstance3D) -> AABB:
	var local := mesh_instance.get_aabb()
	var corners: Array[Vector3] = [
		local.position,
		local.position + Vector3(local.size.x, 0.0, 0.0),
		local.position + Vector3(0.0, local.size.y, 0.0),
		local.position + Vector3(0.0, 0.0, local.size.z),
		local.position + Vector3(local.size.x, local.size.y, 0.0),
		local.position + Vector3(local.size.x, 0.0, local.size.z),
		local.position + Vector3(0.0, local.size.y, local.size.z),
		local.position + local.size,
	]
	var first := mesh_instance.global_transform * corners[0]
	var bounds := AABB(first, Vector3.ZERO)
	for i in range(1, corners.size()):
		bounds = bounds.expand(mesh_instance.global_transform * corners[i])
	return bounds

func _apply_broken_fallback(rock: Node3D) -> void:
	if not _broken_material:
		_broken_material = StandardMaterial3D.new()
		_broken_material.albedo_color = BROKEN_TINT
		_broken_material.roughness = 0.9
	for child in rock.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = _broken_material
	rock.scale = Vector3(rock.scale.x * 1.08, rock.scale.y * 0.55, rock.scale.z * 1.08)

func _configure_rock_intact_visuals(rock: Node3D) -> void:
	var explosion_control := rock.get_node_or_null("RockExplosion_Control") as Node3D
	if explosion_control:
		explosion_control.visible = false
	var legacy_intact := rock.get_node_or_null("PenguinRock") as Node3D
	if legacy_intact:
		legacy_intact.visible = true
	var animated_intact := rock.get_node_or_null("RockExplosion_Control/PenguinRock_Intact_Reference") as Node3D
	if animated_intact:
		animated_intact.visible = false

func _configure_rock_broken_visuals(rock: Node3D) -> void:
	var legacy_intact := rock.get_node_or_null("PenguinRock") as Node3D
	if legacy_intact:
		legacy_intact.visible = false
	var explosion_control := rock.get_node_or_null("RockExplosion_Control") as Node3D
	if explosion_control:
		explosion_control.visible = true
		for child in explosion_control.get_children():
			if child is Node3D:
				(child as Node3D).visible = true
	var animated_intact := rock.get_node_or_null("RockExplosion_Control/PenguinRock_Intact_Reference") as Node3D
	if animated_intact:
		animated_intact.visible = false

func _rock_animation_player(rock: Node3D) -> AnimationPlayer:
	var players := rock.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return null
	return players[0] as AnimationPlayer

func _rock_break_animation_name(player: AnimationPlayer) -> StringName:
	if player.has_animation(BREAK_ANIMATION_NAME):
		return BREAK_ANIMATION_NAME
	return &""

func _build_combined_break_animation(player: AnimationPlayer) -> void:
	if player.has_animation(BREAK_ANIMATION_NAME):
		return
	var combined := Animation.new()
	combined.loop_mode = Animation.LOOP_NONE
	var max_length := 0.0
	for animation_name in player.get_animation_list():
		var action_name := String(animation_name)
		if not action_name.begins_with("RockShard_") or not action_name.contains("Action"):
			continue
		var shard_name := action_name.split("Action", false, 1)[0]
		var source := player.get_animation(animation_name)
		if not source:
			continue
		max_length = maxf(max_length, source.length)
		_copy_shard_tracks(source, combined, shard_name)
	if combined.get_track_count() == 0:
		return
	combined.length = max_length
	var library := player.get_animation_library(&"") if player.has_animation_library(&"") else AnimationLibrary.new()
	if not player.has_animation_library(&""):
		player.add_animation_library(&"", library)
	library.add_animation(BREAK_ANIMATION_NAME, combined)

func _copy_shard_tracks(source: Animation, target_animation: Animation, shard_name: String) -> void:
	var shard_path_prefix := "RockExplosion_Control/%s" % shard_name
	for track_index in range(source.get_track_count()):
		var track_path := String(source.track_get_path(track_index))
		if not track_path.begins_with(shard_path_prefix):
			continue
		var new_track := target_animation.add_track(source.track_get_type(track_index))
		target_animation.track_set_path(new_track, source.track_get_path(track_index))
		target_animation.track_set_interpolation_type(new_track, source.track_get_interpolation_type(track_index))
		for key_index in range(source.track_get_key_count(track_index)):
			target_animation.track_insert_key(
				new_track,
				source.track_get_key_time(track_index, key_index),
				source.track_get_key_value(track_index, key_index),
				source.track_get_key_transition(track_index, key_index)
			)

func _warn_missing_break_animation() -> void:
	if _missing_break_animation_warned:
		return
	_missing_break_animation_warned = true
	push_warning("RockManager: no se pudieron combinar las animaciones RockShard_*Action_* de rock.blend")
