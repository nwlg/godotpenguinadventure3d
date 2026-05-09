extends Node3D

const SPAWN_INTERVAL: float = 2.0 * 30.0   # cada 2 tiles
const SPAWN_Z: float        = -4.5 * 30.0  # fondo del road visible
const DESPAWN_Z: float      = 15.0         # detrás de la cámara

# Posición X del centro de cada trench (road va de -6 a +6)
const TRENCH_CENTER_X_RIGHT: float = 4.0
const TRENCH_CENTER_X_LEFT: float  = 0.7   # ajustar independientemente
# Escala aplicada al objeto (ajusta TRENCH_SCALE_X hasta que mida 4 unidades)
const TRENCH_SCALE_X: float  = 2.0   # ajustar según tamaño del blend
const TRENCH_SCALE_Y: float  = 1.0
const TRENCH_SCALE_Z: float  = 2.0  # trench length

# Detección de colisión
# X: lógica por lado — si el pingüino está más allá del borde interior, cae
const TRENCH_INNER_EDGE_X: float = 0.05  # borde interior de la trench desde el centro del road
const TRENCH_STUMBLE_EDGE_WIDTH: float = 0.75
# Z: distancia desde la cámara donde se comprueba el cruce (el centro visual de la trench)
const TRENCH_TRIGGER_Z: float = 5.2    # tunear: cuando t.position.z cruza este valor se dispara

var target
var ground_manager
var trench_scene: PackedScene

var _next_spawn_dist: float = SPAWN_INTERVAL
var _next_side: int = 1       # +1 derecha, -1 izquierda
var _active: Array[Node3D] = []
var _stage_end_active: bool = false

func is_side_occupied(side: int, z: float, z_margin: float) -> bool:
	for t in _active:
		if int(t.get_meta("side", 0)) == side and absf(t.position.z - z) <= z_margin:
			return true
	return false

func _ready() -> void:
	add_to_group("trench_manager")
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

	if not _stage_end_active and dist >= _next_spawn_dist:
		_spawn_trench(_next_side)
		_next_side = -_next_side
		_next_spawn_dist += SPAWN_INTERVAL

	for i in range(_active.size() - 1, -1, -1):
		var t: Node3D = _active[i]
		t.position.z += fwd * delta
		t.position.x = t.get_meta("side_x") + ground_manager.road_x_at(maxf(-t.position.z, 0.0))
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
			var signed_depth: float = (target.position.x - inner_edge) * float(side)
			if signed_depth >= 0.0 and signed_depth <= TRENCH_STUMBLE_EDGE_WIDTH and target.has_method("enter_stumble"):
				t.set_meta("triggered", true)
				target.enter_stumble(-float(side))
			elif signed_depth > TRENCH_STUMBLE_EDGE_WIDTH:
				t.set_meta("triggered", true)
				target.enter_trench()

func _spawn_trench(side: int) -> void:
	var t := trench_scene.instantiate() as Node3D
	for child in t.find_children("*", "", true, false):
		if child is Camera3D or child is Light3D:
			child.queue_free()
	var center_x: float = TRENCH_CENTER_X_RIGHT if side > 0 else TRENCH_CENTER_X_LEFT
	var sx: float = side * center_x
	t.position = Vector3(sx + ground_manager.road_x_at(maxf(-SPAWN_Z, 0.0)), 0.25, SPAWN_Z)
	t.scale = Vector3(TRENCH_SCALE_X, TRENCH_SCALE_Y, TRENCH_SCALE_Z)
	_disable_trench_shadows(t)
	t.set_meta("side_x", sx)
	t.set_meta("side", side)
	add_child(t)
	_active.append(t)

func reset_stage(start_world_distance: float = 0.0) -> void:
	_stage_end_active = false
	_next_spawn_dist = _next_spawn_after(start_world_distance, SPAWN_INTERVAL)
	_next_side = 1 if int(floor(_next_spawn_dist / SPAWN_INTERVAL)) % 2 == 0 else -1
	_clear_active()

func set_stage_end_active(active: bool) -> void:
	_stage_end_active = active

func _clear_active() -> void:
	for trench in _active:
		if is_instance_valid(trench):
			trench.queue_free()
	_active.clear()

func _next_spawn_after(current_distance: float, interval: float) -> float:
	var next := interval
	while next <= current_distance:
		next += interval
	return next

func _disable_trench_shadows(trench: Node3D) -> void:
	for child in trench.find_children("*", "GeometryInstance3D", true, false):
		var geo := child as GeometryInstance3D
		geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geo.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for child in trench.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		for surface_idx in mesh_instance.get_surface_override_material_count():
			var material := mesh_instance.get_active_material(surface_idx)
			if material is BaseMaterial3D:
				var shadowless := material.duplicate() as BaseMaterial3D
				shadowless.disable_receive_shadows = true
				mesh_instance.set_surface_override_material(surface_idx, shadowless)
