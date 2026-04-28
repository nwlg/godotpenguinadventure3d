extends XROrigin3D

@export var offset: Vector3 = Vector3(0.0, 3.5, 3.5)
@export var look_ahead: Vector3 = Vector3(0.0, 0.0, -5.0)
@export var follow_speed: float = 8.0
@export var hmd_height_compensation: float = 1.6
@export var hmd_lateral_compensation: bool = true

var target: Node3D
var xr_camera: XRCamera3D

func _ready() -> void:
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	xr_camera = get_node_or_null("XRCamera3D") as XRCamera3D

func _process(delta: float) -> void:
	if not target:
		return
	var desired := Vector3(target.global_position.x, 0.0, 0.0) + offset
	if xr_camera:
		if hmd_lateral_compensation:
			desired -= global_transform.basis.x * xr_camera.position.x
		desired.y -= maxf(xr_camera.position.y, hmd_height_compensation)
	else:
		desired.y -= hmd_height_compensation
	global_position = global_position.lerp(desired, follow_speed * delta)
	look_at(Vector3(target.global_position.x, 0.0, target.global_position.z) + look_ahead, Vector3.UP)
