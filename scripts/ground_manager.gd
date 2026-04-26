extends Node3D

const TILE_LENGTH: float = 30.0
const TILE_WIDTH: float = 12.0
const ROAD_SEGMENT_LENGTH: float = TILE_LENGTH / 8.0
const NUM_ROAD_SEGMENTS: int = 56

const TREE_SPACING: float = TILE_LENGTH / 16.0
const TREE_X_OFFSET: float = 7.2
const NUM_TREE_PAIRS: int = 100
const TREE_RECYCLE_Z: float = 8.0
const TREE_SCALE: Vector3 = Vector3(2.0, 4.0, 2.0)
const TREE_ROTATION_STEP_DEGREES: float = 45.0

# Patrón: 5 tiles recto, 3 tiles curva derecha, 5 recto, 3 curva izquierda, repetir
const STRAIGHT_DIST: float = 5.0 * TILE_LENGTH    # 150
const CURVE_DIST: float   = 5.0 * TILE_LENGTH     # 150
const HALF_CYCLE: float   = STRAIGHT_DIST + CURVE_DIST  # 300
const FULL_CYCLE: float   = 2.0 * HALF_CYCLE           # 600
const MAX_SLOPE: float    = 0.225  # +25% más cerrada
const MAX_VISUAL_OFFSET: float = 26.0
const CURVE_VISUAL_START: float = TILE_LENGTH * -0.1 #0.6
const CURVE_VISUAL_FULL: float = TILE_LENGTH * 1.5 #1.4

var trees: Array[Node3D] = []
var tree_sides: Array[int] = []
var target
var shared_mat: ShaderMaterial
var road_mesh_instance: MeshInstance3D
var total_distance: float = 0.0

func _ready() -> void:
	add_to_group("ground_manager")
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	_build_floor_collider()
	_build_visual_tiles()
	_build_trees()

# Intensidad de curva actual: 0 en recta, +1 pico derecha, -1 pico izquierda.
func _curve_intensity() -> float:
	var phase := fmod(total_distance, FULL_CYCLE)
	if phase < 0.0: phase += FULL_CYCLE
	if phase < STRAIGHT_DIST:
		return 0.0
	elif phase < STRAIGHT_DIST + CURVE_DIST:
		var t := (phase - STRAIGHT_DIST) / CURVE_DIST
		return sin(t * PI)
	elif phase < 2.0 * STRAIGHT_DIST + CURVE_DIST:
		return 0.0
	else:
		var t := (phase - 2.0 * STRAIGHT_DIST - CURVE_DIST) / CURVE_DIST
		return -sin(t * PI)

# Desplazamiento visual: 0 cerca del pingüino, MAX_VISUAL_OFFSET en los tiles más lejanos.
# Los tiles cercanos siempre aparecen rectos; la deformación solo existe al fondo.
func road_x_at(distance: float) -> float:
	var ramp := smoothstep(CURVE_VISUAL_START, CURVE_VISUAL_FULL, distance)
	return MAX_VISUAL_OFFSET * _curve_intensity() * ramp

func road_yaw_at(distance: float) -> float:
	var sample_step := 2.0
	var before := road_x_at(maxf(distance - sample_step, 0.0))
	var after := road_x_at(distance + sample_step)
	var dx_dd := (after - before) / (sample_step * 2.0)
	return -atan(dx_dd)

# Velocidad lateral del centro de carretera (para fuerza centrífuga del pingüino).
func road_curve_velocity(fwd_speed: float) -> float:
	return _curve_intensity() * MAX_SLOPE * fwd_speed

func _build_floor_collider() -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	body.add_child(col)
	add_child(body)

func _build_visual_tiles() -> void:
	var shader := load("res://shaders/ground_stripes.gdshader") as Shader
	shared_mat = ShaderMaterial.new()
	shared_mat.shader = shader
	road_mesh_instance = MeshInstance3D.new()
	road_mesh_instance.material_override = shared_mat
	add_child(road_mesh_instance)
	_update_road_mesh()

func _update_road_mesh() -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var scroll := fmod(total_distance, ROAD_SEGMENT_LENGTH)
	if scroll < 0.0:
		scroll += ROAD_SEGMENT_LENGTH
	for i in NUM_ROAD_SEGMENTS + 1:
		var z := TILE_LENGTH + scroll - float(i) * ROAD_SEGMENT_LENGTH
		var distance := maxf(-z, 0.0)
		var center_x := road_x_at(distance)
		var left := center_x - TILE_WIDTH * 0.5
		var right := center_x + TILE_WIDTH * 0.5
		var v := (total_distance + float(i) * ROAD_SEGMENT_LENGTH) / TILE_LENGTH
		vertices.append(Vector3(left, 0.0, z))
		vertices.append(Vector3(right, 0.0, z))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(0.0, v))
		uvs.append(Vector2(1.0, v))
	for i in NUM_ROAD_SEGMENTS:
		var base := i * 2
		indices.append_array(PackedInt32Array([base, base + 2, base + 1, base + 1, base + 2, base + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	road_mesh_instance.mesh = mesh

func _build_trees() -> void:
	var pine := load("res://assets/pine.blend") as PackedScene
	if not pine:
		push_warning("GroundManager: no se pudo cargar pine.blend")
		return
	for i in NUM_TREE_PAIRS:
		var z := TREE_RECYCLE_Z - i * TREE_SPACING
		_spawn_tree(pine, -TREE_X_OFFSET, z, i)

func _spawn_tree(pine: PackedScene, x: float, z: float, index: int) -> void:
	var tree := pine.instantiate() as Node3D
	tree.position = Vector3(x, 0.0, z)
	tree.rotation_degrees.y = float(index % 8) * TREE_ROTATION_STEP_DEGREES
	tree.scale = TREE_SCALE
	for child in tree.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	add_child(tree)
	_align_tree_base_to_road(tree)
	_lighten_tree(tree)
	trees.append(tree)
	tree_sides.append(1 if x > 0 else -1)

func _lighten_tree(tree: Node3D) -> void:
	for child in tree.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if not mesh_instance:
			continue
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _align_tree_base_to_road(tree: Node3D) -> void:
	var min_y := INF
	for child in tree.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if not mesh_instance:
			continue
		var aabb := mesh_instance.get_aabb()
		for x in [aabb.position.x, aabb.position.x + aabb.size.x]:
			for y in [aabb.position.y, aabb.position.y + aabb.size.y]:
				for z in [aabb.position.z, aabb.position.z + aabb.size.z]:
					min_y = minf(min_y, mesh_instance.to_global(Vector3(x, y, z)).y)
	if min_y < INF:
		tree.global_position.y -= min_y

func _process(delta: float) -> void:
	if not target:
		return
	var fwd_speed: float = target.forward_speed
	total_distance += fwd_speed * delta
	var tree_total_span := TREE_SPACING * NUM_TREE_PAIRS

	_update_road_mesh()

	for i in trees.size():
		var tree := trees[i]
		tree.position.z += fwd_speed * delta
		if tree.position.z > TREE_RECYCLE_Z:
			tree.position.z -= tree_total_span
		tree.position.x = float(tree_sides[i]) * TREE_X_OFFSET + road_x_at(maxf(-tree.position.z, 0.0))
