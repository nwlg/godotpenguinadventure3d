extends Node3D

const SPAWN_INTERVAL: float = 8.0 * 30.0  # cada 4 tiles

const HEART_SPEED_X: float      = 1.5   # velocidad lateral (m/s)
const HEART_SPAWN_X: float      = 5.8   # X del borde de spawn (casi en el borde)
const HEART_Y: float            = 2.5   # altura base sobre el suelo
const HEART_BOUNCE_AMP: float   = 0.50  # amplitud de la oscilación Y
const HEART_BOUNCE_FREQ: float  = 6.0   # frecuencia de la oscilación Y
const COLLECT_RADIUS: float     = 1.0   # radio de colecta

const HEART_COLORS: Array[Color] = [
	Color(0.55, 0.0,  0.85),  # purple
	Color(0.0,  0.8,  0.0),   # green
	Color(0.45, 0.85, 1.0),   # light blue
	Color(1.0,  0.9,  0.0),   # yellow
]
const HEART_BLUE_INDEX: int = 2
const HEART_YELLOW_INDEX: int = 3

const HEART_COLOR_CHANGE_SFX_PATH: String = "res://sound/sfx/heart_color_change.wav"

var target
var ground_manager
var heart_scene: PackedScene
var _mats: Array[StandardMaterial3D] = []
var _heart_color_sfx: AudioStreamPlayer

var _next_spawn_dist: float = SPAWN_INTERVAL
var _time: float = 0.0
var _color_index: int = 0
var _was_on_floor: bool = true
var _stage_end_active: bool = false

# Cada entrada: { node, dir_x, phase }
var _active: Array = []

func _ready() -> void:
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	if target and target.has_signal("kingdom_cloud_boosted"):
		target.kingdom_cloud_boosted.connect(_on_kingdom_cloud_boosted)
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	heart_scene = load("res://assets/heart.blend") as PackedScene
	if not heart_scene:
		push_warning("HeartManager: no se pudo cargar heart.blend")
	_heart_color_sfx = AudioStreamPlayer.new()
	_heart_color_sfx.stream = load(HEART_COLOR_CHANGE_SFX_PATH) as AudioStream
	_heart_color_sfx.volume_db = 0.0
	add_child(_heart_color_sfx)
	for col in HEART_COLORS:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 0.65
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.metallic = 0.0
		m.roughness = 0.25
		_mats.append(m)

func _process(delta: float) -> void:
	if not target or not heart_scene:
		return
	_time += delta
	var on_floor: bool = target.is_on_floor()
	if not _was_on_floor and on_floor:
		_cycle_heart_color()
	_was_on_floor = on_floor

	var _fwd: float = target.forward_speed
	var dist: float = ground_manager.total_distance

	if not _stage_end_active and dist >= _next_spawn_dist:
		_spawn_heart()
		_next_spawn_dist += SPAWN_INTERVAL

	for i in range(_active.size() - 1, -1, -1):
		var entry: Dictionary = _active[i]
		var h: Node3D = entry.node
		var dir: float = entry.dir_x
		var phase: float = entry.phase
		var mx: float = entry.mx  # offset X del mesh en el nodo raíz

		h.position.x += dir * HEART_SPEED_X * delta
		h.position.y = HEART_Y + HEART_BOUNCE_AMP * sin(HEART_BOUNCE_FREQ * (_time + phase))

		var visual_x: float = h.position.x + mx  # posición real del mesh en X

		# Colecta (distancia al mesh visual)
		var diff: Vector3 = Vector3(visual_x, h.position.y, h.position.z) - target.position
		if diff.length() < COLLECT_RADIUS:
			var collected_color_index := _color_index
			h.queue_free()
			_active.remove_at(i)
			_on_collected(collected_color_index)
			continue

		# Sale por el lado contrario
		if (dir > 0 and visual_x > HEART_SPAWN_X) or \
		   (dir < 0 and visual_x < -HEART_SPAWN_X):
			h.queue_free()
			_active.remove_at(i)

func _spawn_heart() -> void:
	var h := heart_scene.instantiate() as Node3D
	for child in h.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	for child in h.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Compensar offset del mesh hijo respecto al pivot del blend
	var meshes := h.find_children("*", "MeshInstance3D", true, false)
	var mesh_offset_x: float = 0.0
	if meshes.size() > 0:
		mesh_offset_x = (meshes[0] as Node3D).position.x

	# Lado opuesto al pingüino
	var penguin_on_right: bool = target.position.x >= 0.0
	var dir_x: float = 1.0 if penguin_on_right else -1.0
	var spawn_x: float = -HEART_SPAWN_X if penguin_on_right else HEART_SPAWN_X

	# Restamos el offset para que el mesh visual quede en spawn_x
	h.position = Vector3(spawn_x - mesh_offset_x, HEART_Y, target.position.z)
	_apply_color(h)
	add_child(h)
	_active.append({ "node": h, "dir_x": dir_x, "phase": randf() * TAU, "mx": mesh_offset_x })

func reset_stage(start_world_distance: float = 0.0) -> void:
	_stage_end_active = false
	_next_spawn_dist = _next_spawn_after(start_world_distance, SPAWN_INTERVAL)
	_clear_active()

func set_stage_end_active(active: bool) -> void:
	_stage_end_active = active

func _clear_active() -> void:
	for entry in _active:
		var heart := entry["node"] as Node3D
		if is_instance_valid(heart):
			heart.queue_free()
	_active.clear()

func _next_spawn_after(current_distance: float, interval: float) -> float:
	var next := interval
	while next <= current_distance:
		next += interval
	return next

func _apply_color(h: Node3D) -> void:
	var mat: StandardMaterial3D = _mats[_color_index]
	for child in h.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = mat

func _cycle_heart_color() -> void:
	_color_index = _next_heart_color_index()
	for entry in _active:
		_apply_color(entry.node)
	if _active.size() > 0 and _heart_color_sfx and _heart_color_sfx.stream:
		_heart_color_sfx.play()

func _next_heart_color_index() -> int:
	var next_index := _color_index
	for _i in range(HEART_COLORS.size()):
		next_index = (next_index + 1) % HEART_COLORS.size()
		if not _should_skip_heart_color(next_index):
			return next_index
	return _color_index

func _should_skip_heart_color(color_index: int) -> bool:
	if not target or not target.has_method("has_active_superpower"):
		return false
	if not target.has_active_superpower():
		return false
	return color_index == HEART_BLUE_INDEX or color_index == HEART_YELLOW_INDEX

func _on_kingdom_cloud_boosted() -> void:
	_cycle_heart_color()

func _on_collected(color_index: int) -> void:
	if color_index == HEART_BLUE_INDEX and target and target.has_method("activate_kingdom_cloud"):
		target.activate_kingdom_cloud()
	elif color_index == HEART_YELLOW_INDEX and target and target.has_method("activate_color_power"):
		target.activate_color_power()
