extends Node

enum MainState { LOGO, OPENING, DEMO, GAME }
enum PlaySubstate { NONE, MAP, GAMEPLAY, STAGE_REST }

const LOGO_TEXTURE_PATH: String = "res://assets/logo.png"
const OPENING_TEXTURE_PATH: String = "res://assets/opening.png"
const MAP_TEXTURE_PATH: String = "res://assets/map_base.png"
const OPENING_MUSIC_PATH: String = "res://sound/music/01 - MAIN TITLE.mp3"
const MAP_MUSIC_PATH: String = "res://sound/music/02 - GAME START.mp3"
const GAMEPLAY_MUSIC_PATH: String = "res://sound/music/03 - WOOD-STAGE 1.mp3"
const STAGE_REST_MUSIC_PATH: String = "res://sound/music/04 - STAGE REST.mp3"
const STAGE_END_GUARDIANS_PATH: String = "res://assets/stage_end_guardians.blend"

const LOGO_SECONDS: float = 2.0
const OPENING_SECONDS: float = 16.0
const DEMO_SECONDS: float = 7.0
const MAP_SECONDS: float = 9.0
const STAGE_REST_SECONDS: float = 12.0
const STAGE_DISTANCE: float = 300  #1200.0
const STAGE_END_CLEANUP_DISTANCE: float = 100.0
const STAGE_END_GUARDIANS_DISTANCE: float = 99.0
const STAGE_END_GUARDIANS_Y: float = 2.0
const STAGE_END_GUARDIANS_SCALE: float = 11.0

var stage: int = 0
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
var _screen_image: TextureRect
var _center_label: Label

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
	_cache_gameplay_nodes()
	_enter_logo()

func _process(delta: float) -> void:
	_state_time += delta
	match main_state:
		MainState.LOGO:
			if _state_time >= LOGO_SECONDS:
				_enter_opening()
		MainState.OPENING:
			if _jump_just_pressed():
				stage = 0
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
	_stop_music()
	_show_image(LOGO_TEXTURE_PATH)

func _enter_opening() -> void:
	main_state = MainState.OPENING
	play_substate = PlaySubstate.NONE
	_state_time = 0.0
	_set_gameplay_enabled(false)
	_play_music(OPENING_MUSIC_PATH, true)
	_show_image(OPENING_TEXTURE_PATH)

func _enter_demo() -> void:
	main_state = MainState.DEMO
	play_substate = PlaySubstate.NONE
	_state_time = 0.0
	_set_gameplay_enabled(false)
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
	_reset_gameplay_runtime()
	_reset_stage_managers()
	if _hud_manager and _hud_manager.has_method("reset_stage_counters"):
		_hud_manager.reset_stage_counters()
	_set_gameplay_enabled(false)
	_play_music(MAP_MUSIC_PATH, false)
	_show_image(MAP_TEXTURE_PATH)

func _enter_gameplay() -> void:
	play_substate = PlaySubstate.GAMEPLAY
	_state_time = 0.0
	stage_time = 0.0
	stage_distance = STAGE_DISTANCE
	_gameplay_start_distance = _current_total_distance()
	_set_stage_end_hazards(false)
	_hide_overlay()
	_play_music(GAMEPLAY_MUSIC_PATH, true)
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
		PlaySubstate.STAGE_REST:
			if _state_time >= STAGE_REST_SECONDS:
				_enter_game_map()

func _enter_stage_rest() -> void:
	play_substate = PlaySubstate.STAGE_REST
	_state_time = 0.0
	stage_distance = 0.0
	if _target and _target.has_method("stop_for_stage_rest"):
		_target.stop_for_stage_rest()
	_set_gameplay_enabled(false)
	_play_music(STAGE_REST_MUSIC_PATH, false)
	_hide_overlay()

func _reset_gameplay_runtime() -> void:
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
		_ground_manager.total_distance = 0.0

func _reset_stage_managers() -> void:
	for node in _gameplay_nodes:
		if node.has_method("reset_stage"):
			node.reset_stage()

func _set_stage_end_hazards(active: bool) -> void:
	for node in _gameplay_nodes:
		if node.has_method("set_stage_end_active"):
			node.set_stage_end_active(active)

func _current_total_distance() -> float:
	if _ground_manager and "total_distance" in _ground_manager:
		return float(_ground_manager.total_distance)
	return 0.0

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

func _build_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 100
	add_child(_overlay_layer)

	_screen_image = TextureRect.new()
	_screen_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_screen_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_overlay_layer.add_child(_screen_image)

	_center_label = Label.new()
	_center_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_label.add_theme_font_size_override("font_size", 72)
	_overlay_layer.add_child(_center_label)

func _show_image(path: String) -> void:
	_overlay_layer.visible = true
	_screen_image.visible = true
	_screen_image.texture = load(path) as Texture2D
	_center_label.visible = false
	_center_label.text = ""

func _show_text(text: String) -> void:
	_overlay_layer.visible = true
	_screen_image.visible = false
	_screen_image.texture = null
	_center_label.visible = true
	_center_label.text = text

func _hide_overlay() -> void:
	_overlay_layer.visible = false
	_center_label.text = ""

func _spawn_stage_end_guardians() -> void:
	if not _stage_end_guardians_scene or not _ground_manager:
		return
	_stage_end_guardians_spawned = true
	_stage_end_guardians = _stage_end_guardians_scene.instantiate() as Node3D
	_strip_import_helpers(_stage_end_guardians)
	_stage_end_guardians.scale = Vector3.ONE * STAGE_END_GUARDIANS_SCALE
	_stage_end_guardians.position = Vector3(
		_ground_manager.road_x_at(STAGE_END_GUARDIANS_DISTANCE),
		STAGE_END_GUARDIANS_Y,
		-STAGE_END_GUARDIANS_DISTANCE - 3.0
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
