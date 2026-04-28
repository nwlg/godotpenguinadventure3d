extends Node3D

const TILE_LENGTH: float = 30.0
const TILE_WIDTH: float = 12.0
const NUM_TILES: int = 6

const TREE_SPACING: float = 10.0
const TREE_X_OFFSET: float = 11.5
const NUM_TREE_PAIRS: int = 18
const TREE_RECYCLE_Z: float = 20.0

# Patrón: 5 tiles recto, 3 tiles curva derecha, 5 recto, 3 curva izquierda, repetir
const STRAIGHT_DIST: float = 5.0 * TILE_LENGTH    # 150
const CURVE_DIST: float   = 5.0 * TILE_LENGTH     # 150
const HALF_CYCLE: float   = STRAIGHT_DIST + CURVE_DIST  # 300
const FULL_CYCLE: float   = 2.0 * HALF_CYCLE           # 600
const MAX_SLOPE: float    = 0.225  # +25% más cerrada
const MAX_VISUAL_OFFSET: float = 15.0  # +25% más cerrada

var tiles: Array[MeshInstance3D] = []
var trees: Array[Node3D] = []
var tree_sides: Array[int] = []
var target
var shared_mat: ShaderMaterial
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
	var ramp := smoothstep(TILE_LENGTH * 2.0, TILE_LENGTH * 5.5, distance)
	return MAX_VISUAL_OFFSET * _curve_intensity() * ramp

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
	for i in NUM_TILES:
		var tile := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(TILE_WIDTH, TILE_LENGTH)
		tile.mesh = mesh
		tile.material_override = shared_mat
		tile.position = Vector3(0, 0.0, -i * TILE_LENGTH)
		add_child(tile)
		tiles.append(tile)

func _build_trees() -> void:
	var pine := load("res://assets/pine.blend") as PackedScene
	if not pine:
		push_warning("GroundManager: no se pudo cargar pine.blend")
		return
	for i in NUM_TREE_PAIRS:
		var z := -i * TREE_SPACING
		_spawn_tree(pine, -TREE_X_OFFSET, z, i * 2)
		_spawn_tree(pine,  TREE_X_OFFSET, z, i * 2 + 1)

func _spawn_tree(pine: PackedScene, x: float, z: float, idx: int = 0) -> void:
	var tree := pine.instantiate() as Node3D
	tree.position = Vector3(x, 0.0, z)
	tree.scale = Vector3(6.0, 8.0, 10.0)
	tree.rotation_degrees.y = idx * 45.0
	for child in tree.get_children():
		if child is Camera3D or child is Light3D:
			child.queue_free()
	for child in tree.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tree)
	trees.append(tree)
	tree_sides.append(1 if x > 0 else -1)

func _process(delta: float) -> void:
	if not target:
		return
	var fwd_speed: float = target.forward_speed
	total_distance += fwd_speed * delta
	var tree_total_span := TREE_SPACING * NUM_TREE_PAIRS

	for tile in tiles:
		tile.position.z += fwd_speed * delta
		if tile.position.z > TILE_LENGTH:
			tile.position.z -= TILE_LENGTH * NUM_TILES
		tile.position.x = road_x_at(maxf(-tile.position.z, 0.0))

	for i in trees.size():
		var tree := trees[i]
		tree.position.z += fwd_speed * delta
		if tree.position.z > TREE_RECYCLE_Z:
			tree.position.z -= tree_total_span
		tree.position.x = float(tree_sides[i]) * TREE_X_OFFSET + road_x_at(maxf(-tree.position.z, 0.0))
