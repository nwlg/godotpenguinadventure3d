extends Camera3D

@export var offset: Vector3 = Vector3(8.55, 2.0, -6.0)
@export var look_ahead: Vector3 = Vector3(2.5, 0.0, -9.0)
@export var follow_speed: float = 8.0
@export var orthographic_size: float = 14.5
@export var viewport_offset: Vector2 = Vector2(-1.4, 3.4)
@export var camera_anchor: Vector3 = Vector3.ZERO

var target: Node3D

func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	size = orthographic_size
	h_offset = viewport_offset.x
	v_offset = viewport_offset.y
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")

func _process(delta: float) -> void:
	if not target:
		return
	var desired := camera_anchor + offset
	global_position = global_position.lerp(desired, follow_speed * delta)
	look_at(camera_anchor + look_ahead, Vector3.UP)
