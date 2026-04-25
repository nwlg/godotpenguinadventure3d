extends CharacterBody3D

@export var side_speed: float = 5.0
@export var accel: float = 6.0
@export var decel: float = 8.0
@export var max_speed: float = 24.0
@export var jump_force: float = 8.0
@export var lane_limit: float = 4.5
@export var centrifugal_factor: float = 0.5  # 0 = sin efecto, 1 = máximo

const SINK_DEPTH: float = 0.7
const SINK_SPEED: float = 6.0
const ESCAPE_SPEED_RATIO: float = 0.25

enum State { NORMAL, SINKING, TRAPPED }
var _state: State = State.NORMAL
var _sink_target_y: float = 0.0

var forward_speed: float = 0.0
var _speed_label: Label
var ground_manager

const GRAVITY: float = -20.0

func _ready() -> void:
	add_to_group("player")
	_create_hud()
	await get_tree().process_frame
	_strip_imported_scene_helpers()
	ground_manager = get_tree().get_first_node_in_group("ground_manager")
	_align_feet_to_floor()

func _create_hud() -> void:
	var canvas := CanvasLayer.new()
	_speed_label = Label.new()
	_speed_label.add_theme_font_size_override("font_size", 28)
	_speed_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_speed_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_speed_label.position = Vector2(-160, 12)
	canvas.add_child(_speed_label)
	add_child(canvas)

func _align_feet_to_floor() -> void:
	var model: Node3D = $PentaroModel
	if not model:
		return
	var min_y := INF
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if not mi:
			continue
		var aabb := mi.get_aabb()
		var local_min_y: float = to_local(mi.to_global(aabb.position)).y
		min_y = minf(min_y, local_min_y)
	if min_y < INF:
		model.position.y -= min_y

func _strip_imported_scene_helpers() -> void:
	var model: Node3D = $PentaroModel
	if not model:
		return
	for child in model.find_children("*", "", true, false):
		if child is Camera3D or child is Light3D:
			child.queue_free()

func enter_trench() -> void:
	if _state != State.NORMAL or not is_on_floor():
		return
	forward_speed = 0.0
	velocity = Vector3.ZERO
	_sink_target_y = position.y - SINK_DEPTH
	_state = State.SINKING

func _physics_process(delta: float) -> void:
	if _state == State.SINKING:
		position.y = move_toward(position.y, _sink_target_y, SINK_SPEED * delta)
		if position.y <= _sink_target_y + 0.01:
			position.y = _sink_target_y
			_state = State.TRAPPED
		_speed_label.text = "%.1f km/h" % 0.0
		return

	if _state == State.TRAPPED:
		if Input.is_action_just_pressed("ui_accept"):
			forward_speed = max_speed * ESCAPE_SPEED_RATIO
			velocity.y = jump_force
			_state = State.NORMAL
		_speed_label.text = "%.1f km/h" % 0.0
		return

	if not is_on_floor():
		velocity.y += GRAVITY * delta
	elif Input.is_action_just_pressed("ui_accept"):
		velocity.y = jump_force

	if Input.is_action_pressed("ui_up"):
		forward_speed = minf(forward_speed + accel * delta, max_speed)
	elif Input.is_action_pressed("ui_down"):
		forward_speed = maxf(forward_speed - decel * delta, 0.0)

	var lateral: float = 0.0
	if Input.is_action_pressed("ui_left"):
		lateral = -side_speed
	if Input.is_action_pressed("ui_right"):
		lateral = side_speed

	if ground_manager and forward_speed > 0.0:
		lateral -= ground_manager.road_curve_velocity(forward_speed) * centrifugal_factor

	velocity.x = lateral
	velocity.z = 0.0
	move_and_slide()

	position.x = clampf(position.x, -lane_limit, lane_limit)
	_speed_label.text = "%.1f km/h" % (forward_speed * 3.6)
