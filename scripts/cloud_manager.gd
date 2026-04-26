extends Node3D

const CLOUD_SPACING: float = 60.0
const NUM_CLOUDS: int = 16
const CLOUD_SPEED_FACTOR: float = 0.5
const CLOUD_IDLE_SPEED: float = 2.0
const CLOUD_RECYCLE_Z: float = 20.0
const CLOUD_Y_MIN: float = 10.0
const CLOUD_Y_MAX: float = 16.0
const CLOUD_X_RANGE: float = 25.0
const CLOUD_SCALE: float = 5.0

var clouds: Array[Node3D] = []
var cloud_base_x: Array[float] = []
var target
var ground_manager
var cloud_scenes: Array = []

func _ready() -> void:
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	_load_clouds()
	_build_clouds()

func _load_clouds() -> void:
	var c0 = load("res://assets/cloud0.blend")
	var c1 = load("res://assets/cloud1.blend")
	if c0: cloud_scenes.append(c0)
	if c1: cloud_scenes.append(c1)
	if cloud_scenes.is_empty():
		push_warning("CloudManager: no se pudieron cargar las nubes")

func _build_clouds() -> void:
	if cloud_scenes.is_empty():
		return
	for i in NUM_CLOUDS:
		var scene: PackedScene = cloud_scenes[randi() % cloud_scenes.size()]
		var cloud := scene.instantiate() as Node3D
		var bx := randf_range(-CLOUD_X_RANGE, CLOUD_X_RANGE)
		cloud_base_x.append(bx)
		cloud.position = Vector3(bx, randf_range(CLOUD_Y_MIN, CLOUD_Y_MAX), -i * CLOUD_SPACING)
		cloud.scale = Vector3(CLOUD_SCALE, CLOUD_SCALE, CLOUD_SCALE)
		for child in cloud.get_children():
			if child is Camera3D or child is Light3D:
				child.queue_free()
			elif child is MeshInstance3D:
				child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cloud)
		clouds.append(cloud)

func _process(delta: float) -> void:
	if not target:
		return
	var speed: float = maxf(target.forward_speed * CLOUD_SPEED_FACTOR, CLOUD_IDLE_SPEED)
	var total_span: float = CLOUD_SPACING * NUM_CLOUDS
	for i in clouds.size():
		var cloud := clouds[i]
		cloud.position.z += speed * delta
		if cloud.position.z > CLOUD_RECYCLE_Z:
			cloud.position.z -= total_span
		if ground_manager:
			cloud.position.x = cloud_base_x[i] + ground_manager.road_x_at(maxf(-cloud.position.z, 0.0)) * 0.4
