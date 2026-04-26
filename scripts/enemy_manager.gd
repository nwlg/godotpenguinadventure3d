extends Node3D

const SPAWN_INTERVAL: float = 6.0 * 30.0  # every 6 tiles
const SPAWN_Z: float = -5.0 * 30.0        # far back of visible road
const DESPAWN_Z: float = 18.0             # behind camera
const LANE_LIMIT: float = 4.0
const ENEMY_SPEED: float = 6.0   # velocidad propia hacia la cámara (m/s)
const BOUNCE_HEIGHT: float = 1.55  # altura máxima del bote
const GROUND_DIP: float    = 0.35 # cuánto se hunde en el suelo al tocar
const BOUNCE_FREQ: float = 4.0    # frecuencia del bote (mayor = más rápido)
const MAX_SQUISH_V: float = 0.45  # aplastamiento vertical en impacto
const MAX_SQUISH_H: float = 0.30  # aplastamiento horizontal en cima

var target
var ground_manager
var blob_scene: PackedScene

var _next_spawn_dist: float = SPAWN_INTERVAL
var _active: Array[Node3D] = []
var _time: float = 0.0

func _ready() -> void:
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	blob_scene = load("res://assets/enemy_blob.blend") as PackedScene
	if not blob_scene:
		push_warning("EnemyManager: no se pudo cargar enemy_blob.blend")

func _process(delta: float) -> void:
	if not target or not blob_scene:
		return
	_time += delta
	var fwd: float = target.forward_speed
	var dist: float = ground_manager.total_distance

	if dist >= _next_spawn_dist:
		_spawn_blob()
		_next_spawn_dist += SPAWN_INTERVAL

	for i in range(_active.size() - 1, -1, -1):
		var blob: Node3D = _active[i]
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

func _spawn_blob() -> void:
	var blob := blob_scene.instantiate() as Node3D
	for child in blob.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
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
