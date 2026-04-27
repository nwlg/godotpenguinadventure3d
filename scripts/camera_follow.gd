extends Camera3D

@export var offset: Vector3 = Vector3(0, 3.5, 3.5)
@export var follow_speed: float = 8.0

var target: Node3D

func _ready() -> void:
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")

func _process(delta: float) -> void:
	if not target:
		return
	# El pingüino no avanza en Z, solo se mueve lateralmente y salta.
	# La cámara sigue X e Y pero mantiene Z fija.
	var desired := Vector3(target.global_position.x, 0.0, 0.0) + offset
	global_position = global_position.lerp(desired, follow_speed * delta)
	look_at(Vector3(target.global_position.x, 0.0, target.global_position.z) + Vector3(0, 0.0, -5.0), Vector3.UP)
