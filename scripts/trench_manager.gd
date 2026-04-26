extends Node3D

const LOGICAL_TILE_LENGTH: float = 30.0
const SPAWN_INTERVAL: float = 2.0 * LOGICAL_TILE_LENGTH   # cada 8 segmentos visuales
const SPAWN_Z: float        = -4.5 * LOGICAL_TILE_LENGTH  # fondo del road visible
const DESPAWN_Z: float      = 15.0         # detrás de la cámara

# Posición X del centro de cada trench (road va de -6 a +6)
const TRENCH_CENTER_X_RIGHT: float = 4.0
const TRENCH_CENTER_X_LEFT: float  = 0.7   # ajustar independientemente
# Escala aplicada al objeto (ajusta TRENCH_SCALE_X hasta que mida 4 unidades)
const TRENCH_SCALE_X: float  = 2.0   # ajustar según tamaño del blend
const TRENCH_SCALE_Y: float  = 1.0
const TRENCH_SCALE_Z: float  = 2.0  # trench length
const TRENCH_CURVE_YAW_OFFSET: float = 0.0

# Detección de colisión
# X: lógica por lado — si el pingüino está más allá del borde interior, cae
const TRENCH_INNER_EDGE_X: float = 0.05  # borde interior de la trench desde el centro del road
# Z: distancia desde la cámara donde se comprueba el cruce (el centro visual de la trench)
const TRENCH_TRIGGER_Z: float = 5.2    # tunear: cuando t.position.z cruza este valor se dispara

var target
var ground_manager
var trench_scene: PackedScene

var _next_spawn_dist: float = SPAWN_INTERVAL
var _next_side: int = 1       # +1 derecha, -1 izquierda
var _active: Array[Node3D] = []

func _ready() -> void:
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	trench_scene = load("res://assets/object_trench.blend") as PackedScene
	if not trench_scene:
		push_warning("TrenchManager: no se pudo cargar object_trench.blend")

func _process(delta: float) -> void:
	if not target or not trench_scene:
		return
	var fwd: float = target.forward_speed
	var dist: float = ground_manager.total_distance

	if dist >= _next_spawn_dist:
		_spawn_trench(_next_side)
		_next_side = -_next_side
		_next_spawn_dist += SPAWN_INTERVAL

	for i in range(_active.size() - 1, -1, -1):
		var t: Node3D = _active[i]
		t.position.z += fwd * delta
		_align_trench_to_road(t)
		if t.position.z > DESPAWN_Z:
			t.queue_free()
			_active.remove_at(i)
			continue
		if t.get_meta("triggered", false):
			continue
		var prev_z: float = t.get_meta("prev_z", t.position.z - 1.0)
		t.set_meta("prev_z", t.position.z)
		if prev_z < TRENCH_TRIGGER_Z and t.position.z >= TRENCH_TRIGGER_Z:
			var side: int = t.get_meta("side")
			var road_x: float = ground_manager.road_x_at(0.0)
			var inner_edge: float = side * TRENCH_INNER_EDGE_X + road_x
			var in_range: bool = (side > 0 and target.position.x >= inner_edge) \
							  or (side < 0 and target.position.x <= inner_edge)
			if in_range:
				t.set_meta("triggered", true)
				target.enter_trench()

func _spawn_trench(side: int) -> void:
	var t := trench_scene.instantiate() as Node3D
	for child in t.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	var center_x: float = TRENCH_CENTER_X_RIGHT if side > 0 else TRENCH_CENTER_X_LEFT
	var sx: float = side * center_x
	t.position = Vector3(sx + ground_manager.road_x_at(maxf(-SPAWN_Z, 0.0)), 0.25, SPAWN_Z)
	t.scale = Vector3(TRENCH_SCALE_X, TRENCH_SCALE_Y, TRENCH_SCALE_Z)
	for child in t.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.set_meta("side_x", sx)
	t.set_meta("side", side)
	_align_trench_to_road(t)
	add_child(t)
	_active.append(t)

func _align_trench_to_road(t: Node3D) -> void:
	var distance := maxf(-t.position.z, 0.0)
	t.position.x = t.get_meta("side_x") + ground_manager.road_x_at(distance)
	t.rotation.y = ground_manager.road_yaw_at(distance) + TRENCH_CURVE_YAW_OFFSET
