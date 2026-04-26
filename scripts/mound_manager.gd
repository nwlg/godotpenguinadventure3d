extends Node3D

const LOGICAL_TILE_LENGTH: float = 30.0
const TRENCH_INTERVAL: float = 2.0 * LOGICAL_TILE_LENGTH  # debe coincidir con trench_manager
const SPAWN_Z: float = -4.5 * LOGICAL_TILE_LENGTH
const DESPAWN_Z: float = 15.0

const MOUND_X_RIGHT: float = 2.7   # X del mound lado derecho
const MOUND_X_LEFT: float  = 2.7   # X del mound lado izquierdo (se aplica negativo)
const MOUND_SCALE_X: float = 1.0
const MOUND_SCALE_Y: float = 1.0
const MOUND_SCALE_Z: float = 1.0

var target
var ground_manager
var mound_scene: PackedScene

# Primer mound: un tile lógico después de la primera trench
var _next_mound_dist: float = TRENCH_INTERVAL + LOGICAL_TILE_LENGTH
var _cycle: int = 0  # 0=derecha, 1=izquierda, 2=ambos

var _active: Array[Node3D] = []
var _base_x: Array[float] = []

func _ready() -> void:
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	mound_scene = load("res://assets/mound.blend") as PackedScene
	if not mound_scene:
		push_warning("MoundManager: no se pudo cargar mound.blend")

func _process(delta: float) -> void:
	if not target or not mound_scene:
		return
	var fwd: float = target.forward_speed
	var dist: float = ground_manager.total_distance

	if dist >= _next_mound_dist:
		match _cycle:
			0: _spawn(MOUND_X_RIGHT)
			1: _spawn(-MOUND_X_LEFT)
			2: _spawn(MOUND_X_RIGHT); _spawn(-MOUND_X_LEFT)
		_cycle = (_cycle + 1) % 3
		_next_mound_dist += TRENCH_INTERVAL

	for i in range(_active.size() - 1, -1, -1):
		var m: Node3D = _active[i]
		m.position.z += fwd * delta
		m.position.x = _base_x[i] + ground_manager.road_x_at(maxf(-m.position.z, 0.0))
		if m.position.z > DESPAWN_Z:
			m.queue_free()
			_active.remove_at(i)
			_base_x.remove_at(i)

func _spawn(base_x: float) -> void:
	var m := mound_scene.instantiate() as Node3D
	for child in m.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	for child in m.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(base_x + ground_manager.road_x_at(maxf(-SPAWN_Z, 0.0)), 0.0, SPAWN_Z)
	m.scale = Vector3(MOUND_SCALE_X, MOUND_SCALE_Y, MOUND_SCALE_Z)
	add_child(m)
	_active.append(m)
	_base_x.append(base_x)
