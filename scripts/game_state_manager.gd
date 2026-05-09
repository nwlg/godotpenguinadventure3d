extends Node

enum MainState { LOGO, OPENING, DEMO, GAME }
enum PlaySubstate { NONE, MAP, GAMEPLAY, DEATH, STAGE_REST, GAME_OVER }

const LOGO_TEXTURE_PATH: String = "res://assets/logo.png"
const OPENING_TEXTURE_PATHS: Array[String] = [
	"res://assets/opening_00.png",
	"res://assets/opening_01.png",
	"res://assets/opening_02.png",
	"res://assets/opening_03.png",
	"res://assets/opening_04.png",
	"res://assets/opening_05.png",
	"res://assets/opening_06.png",
	"res://assets/opening_07.png",
	"res://assets/opening_08.png",
	"res://assets/opening_09.png",
]
const MAP_TEXTURE_PATH: String = "res://assets/map_base.png"
const OPENING_MUSIC_PATH: String = "res://sound/music/01 - MAIN TITLE.mp3"
const MAP_MUSIC_PATH: String = "res://sound/music/02 - GAME START.mp3"
const GAMEPLAY_MUSIC_PATH: String = "res://sound/music/03 - WOOD-STAGE 1.mp3"
const STAGE_REST_MUSIC_PATH: String = "res://sound/music/04 - STAGE REST.mp3"
const STAGE_END_GUARDIANS_PATH: String = "res://assets/stage_end_guardians.blend"

const LOGO_SECONDS: float = 2.0
const OPENING_SECONDS: float = 16.0
const OPENING_FIRST_IMAGE_SECONDS: float = 4.0
const OPENING_SEQUENCE_IMAGE_SECONDS: float = 0.1
const DEMO_SECONDS: float = 7.0
const MAP_SECONDS: float = 9.0
const DEATH_SECONDS: float = 4.0
const GAME_OVER_SECONDS: float = 10.0
const STAGE_REST_SECONDS: float = 12.0
const STARTING_LIVES: int = 3
const HUD_DISTANCE_PER_WORLD_DISTANCE: float = 0.5
const STAGE_DISTANCE: float = 900.0
const STAGE_END_CLEANUP_DISTANCE: float = 100.0
const STAGE_END_GUARDIANS_DISTANCE: float = 120.0
const STAGE_END_GUARDIANS_Y: float = 2.0
const STAGE_END_GUARDIANS_SCALE: float = 11.0
const VR_SCREEN_DISTANCE: float = 2.4
const VR_TEXT_PIXEL_SIZE: float = 0.008
const VR_SCREEN_SIZE: Vector2 = Vector2(3.2, 1.8)
const VR_TEXT_FONT_SIZE: int = 96
const VR_BLACK_ROOM_RADIUS: float = 18.0

var stage: int = 0
var lives: int = STARTING_LIVES
var main_state: MainState = MainState.LOGO
var play_substate: PlaySubstate = PlaySubstate.NONE
var stage_time: float = 0.0
var stage_distance: float = STAGE_DISTANCE

var _state_time: float = 0.0
var _gameplay_start_distance: float = 0.0
var _gameplay_nodes: Array[Node] = []
var _target: Node3D
var _ground_manager
var _hud_manager
var _music_player: AudioStreamPlayer
var _stage_end_guardians_scene: PackedScene
var _stage_end_guardians: Node3D
var _stage_end_cleanup_started: bool = false
var _stage_end_guardians_spawned: bool = false
var _xr_right: XRController3D
var _vr_jump_was_pressed: bool = false

var _overlay_layer: CanvasLayer
var _text_background: ColorRect
var _screen_image: TextureRect
var _center_label: Label
var _map_lives_band: ColorRect
var _map_lives_label: Label
var _vr_screen_root: Node3D
var _vr_screen_mesh: MeshInstance3D
var _vr_screen_material: StandardMaterial3D
var _vr_center_label: Label3D
var _vr_lives_label: Label3D
var _vr_black_room: MeshInstance3D
var _opening_image_index: int = -1

func _ready() -> void:
	add_to_group("game_state_manager")
	await get_tree().process_frame
	_target = get_tree().get_first_node_in_group("player") as Node3D
	_ground_manager = get_tree().get_first_node_in_group("ground_manager")
	_hud_manager = get_tree().get_first_node_in_group("hud_manager")
	_music_player = get_tree().root.find_child("Music", true, false) as AudioStreamPlayer
	_stage_end_guardians_scene = load(STAGE_END_GUARDIANS_PATH) as PackedScene
	if not _stage_end_guardians_scene:
		push_warning("GameStateManager: could not load stage_end_guardians.blend")
	_xr_right = get_tree().root.find_child("XRControllerRight", true, false) as XRController3D
	_build_overlay()
	_build_vr_overlay()
	_cache_gameplay_nodes()
	_enter_logo()

func _process(delta: float) -> void:
	_state_time += delta
	match main_state:
		MainState.LOGO:
			if _state_time >= LOGO_SECONDS:
				_enter_opening()
		MainState.OPENING:
			_update_opening_image()
			if _jump_just_pressed():
				stage = 0
				lives = STARTING_LIVES
				_enter_game_map()
			elif _state_time >= OPENING_SECONDS:
				_enter_demo()
		MainState.DEMO:
			if _jump_just_pressed() or _state_time >= DEMO_SECONDS:
				_enter_opening()
		MainState.GAME:
			_update_game(delta)

func _enter_logo() -> void:
	main_state = MainState.LOGO
	play_substate = PlaySubstate.NONE
	_state_time = 0.0
	_set_gameplay_enabled(false)
	_set_gameplay_visible(false)
	_stop_music()
	_show_image(LOGO_TEXTURE_PATH)

func _enter_opening() -> void:
	main_state = MainState.OPENING
	play_substate = PlaySubstate.NONE
	_state_time = 0.0
	_set_gameplay_enabled(false)
	_set_gameplay_visible(false)
	_play_music(OPENING_MUSIC_PATH, true)
	_opening_image_index = -1
	_update_opening_image()

func _enter_demo() -> void:
	main_state = MainState.DEMO
	play_substate = PlaySubstate.NONE
	_state_time = 0.0
	_set_gameplay_enabled(false)
	_set_gameplay_visible(false)
	_stop_music()
	_show_text("DEMO")

func _enter_game_map() -> void:
	main_state = MainState.GAME
	play_substate = PlaySubstate.MAP
	_state_time = 0.0
	stage += 1
	stage_time = 0.0
	stage_distance = STAGE_DISTANCE
	_stage_end_cleanup_started = false
	_stage_end_guardians_spawned = false
	_clear_stage_end_guardians()
	_reset_gameplay_runtime(stage_distance)
	_reset_stage_managers(_current_world_distance())
	if _hud_manager and _hud_manager.has_method("reset_stage_counters"):
		_hud_manager.reset_stage_counters(stage_distance)
	_set_gameplay_enabled(false)
	_set_gameplay_visible(false)
	_play_music(MAP_MUSIC_PATH, false)
	_show_map()

func _enter_life_map() -> void:
	play_substate = PlaySubstate.MAP
	_state_time = 0.0
	stage_time = 0.0
	_stage_end_cleanup_started = stage_distance <= STAGE_END_CLEANUP_DISTANCE
	_stage_end_guardians_spawned = false
	_clear_stage_end_guardians()
	_reset_gameplay_runtime(stage_distance)
	_reset_stage_managers(_current_world_distance())
	if _hud_manager and _hud_manager.has_method("reset_stage_counters"):
		_hud_manager.reset_stage_counters(stage_distance)
	_set_gameplay_enabled(false)
	_set_gameplay_visible(false)
	_play_music(MAP_MUSIC_PATH, false)
	_show_map()

func _enter_gameplay() -> void:
	play_substate = PlaySubstate.GAMEPLAY
	_state_time = 0.0
	stage_time = 0.0
	_gameplay_start_distance = _current_total_distance() - (STAGE_DISTANCE - stage_distance)
	_set_stage_end_hazards(false)
	_hide_overlay()
	_recenter_xr_view()
	_play_music(GAMEPLAY_MUSIC_PATH, true)
	_set_gameplay_visible(true)
	_set_gameplay_enabled(true)

func _update_game(delta: float) -> void:
	match play_substate:
		PlaySubstate.MAP:
			if _state_time >= MAP_SECONDS:
				_enter_gameplay()
		PlaySubstate.GAMEPLAY:
			stage_time += delta
			var traveled_distance: float = _current_total_distance() - _gameplay_start_distance
			stage_distance = maxf(0.0, STAGE_DISTANCE - traveled_distance)
			if not _stage_end_cleanup_started and stage_distance <= STAGE_END_CLEANUP_DISTANCE:
				_stage_end_cleanup_started = true
				_set_stage_end_hazards(true)
			if not _stage_end_guardians_spawned and stage_distance <= STAGE_END_GUARDIANS_DISTANCE:
				_spawn_stage_end_guardians()
			_update_stage_end_guardians(delta)
			if stage_distance <= 0.0:
				_enter_stage_rest()
		PlaySubstate.DEATH:
			if _state_time >= DEATH_SECONDS:
				_finish_death()
		PlaySubstate.STAGE_REST:
			if _state_time >= STAGE_REST_SECONDS:
				_enter_game_map()
		PlaySubstate.GAME_OVER:
			if _state_time >= GAME_OVER_SECONDS:
				_enter_opening()

func request_player_death(reason: StringName = &"hazard") -> void:
	if main_state != MainState.GAME or play_substate != PlaySubstate.GAMEPLAY:
		return
	if reason != &"time" and _target and _target.has_method("has_active_color_power") and _target.has_active_color_power():
		return
	_enter_death()

func _enter_death() -> void:
	play_substate = PlaySubstate.DEATH
	_state_time = 0.0
	if _target and _target.has_method("play_death"):
		_target.play_death()
	_set_gameplay_enabled(false)
	_set_gameplay_visible(true)
	_hide_overlay()
	_stop_music()

func _finish_death() -> void:
	lives = maxi(lives - 1, 0)
	if lives <= 0:
		_enter_game_over()
		return
	_enter_life_map()

func _enter_game_over() -> void:
	play_substate = PlaySubstate.GAME_OVER
	_state_time = 0.0
	_clear_stage_end_guardians()
	_reset_stage_managers(_current_world_distance())
	_set_gameplay_enabled(false)
	_set_gameplay_visible(false)
	_stop_music()
	_show_text("GAME OVER")

func _enter_stage_rest() -> void:
	play_substate = PlaySubstate.STAGE_REST
	_state_time = 0.0
	stage_distance = 0.0
	if _target and _target.has_method("stop_for_stage_rest"):
		_target.stop_for_stage_rest()
	_set_gameplay_visible(true)
	_set_gameplay_enabled(false)
	_play_music(STAGE_REST_MUSIC_PATH, false)
	_hide_overlay()

func _reset_gameplay_runtime(remaining_distance: float = STAGE_DISTANCE) -> void:
	if _target:
		if _target.has_method("reset_for_stage_start"):
			_target.reset_for_stage_start()
		else:
			_target.position = Vector3(0.0, 0.75, 0.0)
			if "velocity" in _target:
				_target.velocity = Vector3.ZERO
			if "forward_speed" in _target:
				_target.forward_speed = 0.0
	if _ground_manager and "total_distance" in _ground_manager:
		_ground_manager.total_distance = _hud_to_world_distance(STAGE_DISTANCE - remaining_distance)

func _reset_stage_managers(start_world_distance: float = 0.0) -> void:
	for node in _gameplay_nodes:
		if node.has_method("reset_stage"):
			node.reset_stage(start_world_distance)

func _set_stage_end_hazards(active: bool) -> void:
	for node in _gameplay_nodes:
		if node.has_method("set_stage_end_active"):
			node.set_stage_end_active(active)

func _current_total_distance() -> float:
	if _ground_manager and "total_distance" in _ground_manager:
		return _world_to_hud_distance(float(_ground_manager.total_distance))
	return 0.0

func _current_world_distance() -> float:
	if _ground_manager and "total_distance" in _ground_manager:
		return float(_ground_manager.total_distance)
	return 0.0

func _world_to_hud_distance(world_distance: float) -> float:
	return world_distance * HUD_DISTANCE_PER_WORLD_DISTANCE

func _hud_to_world_distance(hud_distance: float) -> float:
	return hud_distance / HUD_DISTANCE_PER_WORLD_DISTANCE

func _cache_gameplay_nodes() -> void:
	var node_names: Array[StringName] = [
		&"Penguin",
		&"GroundManager",
		&"CloudManager",
		&"EnemyManager",
		&"TrenchManager",
		&"MoundManager",
		&"HeartManager",
		&"ShotManager",
		&"RockManager",
	]
	for node_name in node_names:
		var node := get_parent().get_node_or_null(NodePath(node_name))
		if node:
			_gameplay_nodes.append(node)

func _set_gameplay_enabled(enabled: bool) -> void:
	for node in _gameplay_nodes:
		node.set_process(enabled)
		node.set_physics_process(enabled)
	if _target and "forward_speed" in _target and not enabled:
		_target.forward_speed = 0.0

func _set_gameplay_visible(visible: bool) -> void:
	for node in _gameplay_nodes:
		if node is Node3D:
			(node as Node3D).visible = visible

func _build_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 100
	add_child(_overlay_layer)

	_text_background = ColorRect.new()
	_text_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text_background.color = Color.BLACK
	_text_background.visible = false
	_overlay_layer.add_child(_text_background)

	_screen_image = TextureRect.new()
	_screen_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_screen_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_overlay_layer.add_child(_screen_image)

	_map_lives_band = ColorRect.new()
	_map_lives_band.color = Color(0.0, 0.0, 0.0, 0.9)
	_map_lives_band.anchor_left = 0.0
	_map_lives_band.anchor_right = 1.0
	_map_lives_band.anchor_top = 1.0
	_map_lives_band.anchor_bottom = 1.0
	_map_lives_band.offset_top = -64.0
	_map_lives_band.offset_bottom = 0.0
	_map_lives_band.visible = false
	_overlay_layer.add_child(_map_lives_band)

	_map_lives_label = Label.new()
	_map_lives_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_lives_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_lives_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_map_lives_label.add_theme_font_size_override("font_size", 34)
	_map_lives_label.add_theme_color_override("font_color", Color.WHITE)
	_map_lives_band.add_child(_map_lives_label)

	_center_label = Label.new()
	_center_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_label.add_theme_font_size_override("font_size", 72)
	_overlay_layer.add_child(_center_label)

func _build_vr_overlay() -> void:
	var xr_origin := get_tree().root.find_child("XROrigin3D", true, false) as XROrigin3D
	if not xr_origin:
		return

	_vr_black_room = MeshInstance3D.new()
	_vr_black_room.name = "VRBlackRoom"
	var sphere := SphereMesh.new()
	sphere.radius = VR_BLACK_ROOM_RADIUS
	sphere.height = VR_BLACK_ROOM_RADIUS * 2.0
	_vr_black_room.mesh = sphere
	var black_mat := StandardMaterial3D.new()
	black_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black_mat.albedo_color = Color.BLACK
	black_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	black_mat.render_priority = -1
	_vr_black_room.material_override = black_mat
	_vr_black_room.visible = false
	xr_origin.add_child(_vr_black_room)

	_vr_screen_root = Node3D.new()
	_vr_screen_root.name = "VRStateScreen"
	_vr_screen_root.position = Vector3(0.0, 1.0, -VR_SCREEN_DISTANCE)
	_vr_screen_root.visible = false
	xr_origin.add_child(_vr_screen_root)

	_vr_screen_mesh = MeshInstance3D.new()
	_vr_screen_mesh.name = "Image"
	var quad := QuadMesh.new()
	quad.size = VR_SCREEN_SIZE
	_vr_screen_mesh.mesh = quad
	_vr_screen_material = StandardMaterial3D.new()
	_vr_screen_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vr_screen_material.no_depth_test = true
	_vr_screen_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_vr_screen_material.render_priority = 1
	_vr_screen_mesh.material_override = _vr_screen_material
	_vr_screen_root.add_child(_vr_screen_mesh)

	_vr_center_label = Label3D.new()
	_vr_center_label.name = "Text"
	_vr_center_label.position = Vector3(0.0, 0.0, 0.02)
	_vr_center_label.font_size = VR_TEXT_FONT_SIZE
	_vr_center_label.pixel_size = VR_TEXT_PIXEL_SIZE
	_vr_center_label.modulate = Color.WHITE
	_vr_center_label.no_depth_test = true
	_vr_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vr_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vr_screen_root.add_child(_vr_center_label)

	_vr_lives_label = Label3D.new()
	_vr_lives_label.name = "Lives"
	_vr_lives_label.position = Vector3(0.0, -1.02, 0.02)
	_vr_lives_label.font_size = int(VR_TEXT_FONT_SIZE * 0.5)
	_vr_lives_label.pixel_size = VR_TEXT_PIXEL_SIZE
	_vr_lives_label.modulate = Color.WHITE
	_vr_lives_label.no_depth_test = true
	_vr_lives_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vr_lives_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vr_lives_label.visible = false
	_vr_screen_root.add_child(_vr_lives_label)

func _show_map() -> void:
	_show_image(MAP_TEXTURE_PATH)
	_screen_image.offset_bottom = -64.0
	_map_lives_label.text = "LIVES %d" % lives
	_map_lives_band.visible = true
	if _vr_lives_label:
		_vr_lives_label.text = "LIVES %d" % lives
		_vr_lives_label.visible = true

func _show_image(path: String, recenter_vr: bool = true) -> void:
	_overlay_layer.visible = true
	if _text_background:
		_text_background.visible = false
	_screen_image.visible = true
	_screen_image.offset_bottom = 0.0
	_screen_image.texture = load(path) as Texture2D
	_center_label.visible = false
	_center_label.text = ""
	if _map_lives_band:
		_map_lives_band.visible = false
	_show_vr_image(_screen_image.texture, recenter_vr)

func _show_text(text: String) -> void:
	_overlay_layer.visible = true
	if _text_background:
		_text_background.visible = true
	_screen_image.visible = false
	_screen_image.texture = null
	_center_label.visible = true
	_center_label.text = text
	if _map_lives_band:
		_map_lives_band.visible = false
	_show_vr_text(text)

func _hide_overlay() -> void:
	_overlay_layer.visible = false
	_center_label.text = ""
	if _text_background:
		_text_background.visible = false
	if _map_lives_band:
		_map_lives_band.visible = false
	if _vr_screen_root:
		_vr_screen_root.visible = false
	if _vr_black_room:
		_vr_black_room.visible = false

func _update_opening_image() -> void:
	var image_index := 0
	if _state_time >= OPENING_FIRST_IMAGE_SECONDS:
		var sequence_time := _state_time - OPENING_FIRST_IMAGE_SECONDS
		image_index = 1 + int(floor(sequence_time / OPENING_SEQUENCE_IMAGE_SECONDS))
		image_index = clampi(image_index, 1, OPENING_TEXTURE_PATHS.size() - 1)
	if image_index == _opening_image_index:
		return
	var recenter_vr := _opening_image_index == -1
	_opening_image_index = image_index
	_show_image(OPENING_TEXTURE_PATHS[image_index], recenter_vr)

func _recenter_xr_view() -> void:
	if get_viewport().use_xr:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)

func is_stage_timer_running() -> bool:
	return main_state == MainState.GAME and play_substate == PlaySubstate.GAMEPLAY

func _show_vr_image(texture: Texture2D, recenter: bool = true) -> void:
	if not _vr_screen_root or not _vr_screen_material:
		return
	if recenter:
		_recenter_xr_view()
	_vr_screen_root.visible = true
	if _vr_black_room:
		_vr_black_room.visible = true
	_vr_screen_mesh.visible = true
	_vr_screen_material.albedo_texture = texture
	_vr_center_label.visible = false
	_vr_center_label.text = ""
	if _vr_lives_label:
		_vr_lives_label.visible = false

func _show_vr_text(text: String) -> void:
	if not _vr_screen_root:
		return
	_recenter_xr_view()
	_vr_screen_root.visible = true
	if _vr_black_room:
		_vr_black_room.visible = true
	_vr_screen_mesh.visible = false
	_vr_center_label.visible = true
	_vr_center_label.text = text
	if _vr_lives_label:
		_vr_lives_label.visible = false

func _spawn_stage_end_guardians() -> void:
	if not _stage_end_guardians_scene or not _ground_manager:
		return
	_stage_end_guardians_spawned = true
	_stage_end_guardians = _stage_end_guardians_scene.instantiate() as Node3D
	_strip_import_helpers(_stage_end_guardians)
	for child in _stage_end_guardians.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stage_end_guardians.scale = Vector3.ONE * STAGE_END_GUARDIANS_SCALE
	var guardian_world_distance := _hud_to_world_distance(STAGE_END_GUARDIANS_DISTANCE)
	_stage_end_guardians.position = Vector3(
		_ground_manager.road_x_at(guardian_world_distance),
		STAGE_END_GUARDIANS_Y,
		-guardian_world_distance - 3.0
	)
	get_parent().add_child(_stage_end_guardians)

func _update_stage_end_guardians(delta: float) -> void:
	if not _stage_end_guardians or not is_instance_valid(_stage_end_guardians) or not _target:
		return
	var fwd: float = _target.forward_speed
	_stage_end_guardians.position.z += fwd * delta
	if _ground_manager:
		_stage_end_guardians.position.x = _ground_manager.road_x_at(maxf(-_stage_end_guardians.position.z, 0.0))

func _clear_stage_end_guardians() -> void:
	if _stage_end_guardians and is_instance_valid(_stage_end_guardians):
		_stage_end_guardians.queue_free()
	_stage_end_guardians = null

func _strip_import_helpers(node: Node) -> void:
	for child in node.find_children("*", "", true, false):
		if child is Camera3D or child is Light3D:
			child.queue_free()

func _play_music(path: String, loop: bool) -> void:
	if not _music_player:
		return
	var stream := load(path) as AudioStream
	if not stream:
		push_warning("GameStateManager: could not load music %s" % path)
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = loop
	if _music_player.stream != stream:
		_music_player.stop()
		_music_player.stream = stream
	if not _music_player.playing:
		_music_player.play()

func _stop_music() -> void:
	if _music_player:
		_music_player.stop()

func _jump_just_pressed() -> bool:
	if Input.is_action_just_pressed("ui_accept"):
		return true
	for device in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(device, JOY_BUTTON_A):
			return true
	if _xr_right:
		var vr_pressed := _xr_right.is_button_pressed("trigger_click")
		var vr_just_pressed := vr_pressed and not _vr_jump_was_pressed
		_vr_jump_was_pressed = vr_pressed
		if vr_just_pressed:
			return true
	else:
		_vr_jump_was_pressed = false
	return false
