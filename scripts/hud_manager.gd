extends Node3D

const SPEED_SQUARES: int = 8
const SPEED_WHITE_SQUARES: int = 6
const SPEED_PER_SQUARE_KMH: float = 6.5
const TIME_START: int = 250
const TIME_TICK_SEC: float = 0.5
const HUD_DISTANCE_PER_WORLD_DISTANCE: float = 0.5
const DIST_START: float = 1200.0
const HUD_FONT_SIZE: int = 20
const SQUARE_W: int = 14
const SQUARE_H: int = 22
const SQUARE_SEP: int = 2
const HUD_HEIGHT: int = 36
const VR_HUD_DISTANCE: float = 1.8
const VR_HUD_Y: float = -0.42
const VR_LABEL_PIXEL_SIZE: float = 0.00115
const VR_LABEL_FONT_SIZE: int = 36+20+20
const VR_SPEED_SQUARE_SIZE: Vector2 = Vector2(0.035, 0.06)
const VR_SPEED_SQUARE_SEP: float = 0.012
const VR_TIME_X: float = -1.25
const VR_DIST_X: float = -0.62
const VR_STAGE_X: float = 0.00
const VR_FISH_X: float = 0.58
const VR_SPEED_LABEL_X: float = 1.08
const VR_SPEED_START_X: float = 1.23

var _time_left: int = TIME_START
var _dist_left: float = DIST_START
var _fish_count: int = 0
var _time_acc: float = 0.0
var _time_expired_sent: bool = false
var target: Node3D
var game_state_manager

var _time_label: Label
var _dist_label: Label
var _stage_label: Label
var _fish_label: Label
var _speed_squares: Array[ColorRect] = []
var _vr_hud: Node3D
var _vr_time_label: Label3D
var _vr_dist_label: Label3D
var _vr_stage_label: Label3D
var _vr_fish_label: Label3D
var _vr_speed_squares: Array[MeshInstance3D] = []
var _vr_speed_materials: Array[StandardMaterial3D] = []

func _ready() -> void:
	add_to_group("hud_manager")
	await get_tree().process_frame
	target = get_tree().get_first_node_in_group("player")
	game_state_manager = get_tree().get_first_node_in_group("game_state_manager")
	var mm := get_tree().get_first_node_in_group("mound_manager")
	if mm and mm.has_signal("fish_caught"):
		mm.fish_caught.connect(_on_fish_caught)
	_build_hud()
	if OS.get_name() == "Android" or get_viewport().use_xr:
		_build_vr_hud()

func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)

	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.9)
	bg.anchor_left = 0.0
	bg.anchor_right = 1.0
	bg.anchor_top = 1.0
	bg.anchor_bottom = 1.0
	bg.offset_top = -HUD_HEIGHT
	bg.offset_bottom = 0.0
	canvas.add_child(bg)

	var row := HBoxContainer.new()
	row.anchor_left = 0.0
	row.anchor_right = 1.0
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_top = -HUD_HEIGHT
	row.offset_bottom = 0.0
	row.add_theme_constant_override("separation", 16)
	canvas.add_child(row)

	row.add_child(_pad(10))

	_time_label = _label("TIME%03d" % TIME_START)
	row.add_child(_time_label)

	_dist_label = _label("DIST%04d" % int(DIST_START))
	row.add_child(_dist_label)

	_stage_label = _label("STAGE%02d" % 0)
	row.add_child(_stage_label)

	_fish_label = _label("🐟%03d" % 0)
	row.add_child(_fish_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	row.add_child(_label("SP"))

	row.add_child(_pad(SQUARE_SEP))
	for i in range(SPEED_SQUARES):
		var sq := ColorRect.new()
		sq.custom_minimum_size = Vector2(SQUARE_W, SQUARE_H)
		sq.color = _sq_color(i, false)
		_speed_squares.append(sq)
		row.add_child(sq)
		if i < SPEED_SQUARES - 1:
			row.add_child(_pad(SQUARE_SEP))

	row.add_child(_pad(10))

func _label(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", HUD_FONT_SIZE)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _pad(px: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, 0)
	return c

func _build_vr_hud() -> void:
	var xr_origin := get_tree().root.find_child("XROrigin3D", true, false) as XROrigin3D
	if not xr_origin:
		push_warning("HudManager: no se encontro XROrigin3D para HUD VR")
		return

	_vr_hud = Node3D.new()
	_vr_hud.name = "VRHud"
	_vr_hud.position = Vector3(0.0, VR_HUD_Y, -VR_HUD_DISTANCE)
	xr_origin.add_child(_vr_hud)

	_vr_time_label = _vr_label("TIME %03d" % TIME_START, Vector3(VR_TIME_X, 0.005, 0.01))
	_vr_hud.add_child(_vr_time_label)

	_vr_dist_label = _vr_label("DIST %04d" % int(DIST_START), Vector3(VR_DIST_X, 0.005, 0.01))
	_vr_hud.add_child(_vr_dist_label)

	_vr_stage_label = _vr_label("STAGE %02d" % 0, Vector3(VR_STAGE_X, 0.005, 0.01))
	_vr_hud.add_child(_vr_stage_label)

	_vr_fish_label = _vr_label("FISH %03d" % 0, Vector3(VR_FISH_X, 0.005, 0.01))
	_vr_hud.add_child(_vr_fish_label)

	var sp_label := _vr_label("SP", Vector3(VR_SPEED_LABEL_X, 0.005, 0.01))
	_vr_hud.add_child(sp_label)

	var start_x := VR_SPEED_START_X
	for i in range(SPEED_SQUARES):
		var sq := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = VR_SPEED_SQUARE_SIZE
		sq.mesh = mesh
		sq.position = Vector3(start_x + i * (VR_SPEED_SQUARE_SIZE.x + VR_SPEED_SQUARE_SEP), -0.002, 0.01)
		var mat := _vr_material(_sq_color(i, false))
		sq.material_override = mat
		_vr_speed_materials.append(mat)
		_vr_speed_squares.append(sq)
		_vr_hud.add_child(sq)

func _vr_label(txt: String, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font_size = VR_LABEL_FONT_SIZE
	l.pixel_size = VR_LABEL_PIXEL_SIZE
	l.modulate = Color.WHITE
	l.no_depth_test = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = pos
	return l

func _vr_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	return mat

func _sq_color(idx: int, filled: bool) -> Color:
	var is_red := idx >= SPEED_WHITE_SQUARES
	if filled:
		return Color(1.0, 0.15, 0.15) if is_red else Color.WHITE
	return Color(0.28, 0.0, 0.0) if is_red else Color(0.2, 0.2, 0.2)

func _process(delta: float) -> void:
	if not target:
		return

	if not game_state_manager or game_state_manager.is_stage_timer_running():
		_time_acc += delta
		while _time_acc >= TIME_TICK_SEC:
			_time_acc -= TIME_TICK_SEC
			_time_left = maxi(_time_left - 1, 0)
			if _time_left <= 0 and not _time_expired_sent:
				_time_expired_sent = true
				if game_state_manager and game_state_manager.has_method("request_player_death"):
					game_state_manager.request_player_death(&"time")

	var fwd: float = target.forward_speed
	if game_state_manager and "stage_distance" in game_state_manager:
		_dist_left = maxf(float(game_state_manager.stage_distance), 0.0)
	else:
		_dist_left = maxf(_dist_left - fwd * delta * HUD_DISTANCE_PER_WORLD_DISTANCE, 0.0)

	_time_label.text = "TIME %03d" % _time_left
	_dist_label.text = "DIST %04d" % int(_dist_left)
	_stage_label.text = "STAGE %02d" % _current_stage()
	_fish_label.text = "🐟%03d" % _fish_count
	if _vr_time_label:
		_vr_time_label.text = "TIME %03d" % _time_left
		_vr_dist_label.text = "DIST %04d" % int(_dist_left)
		_vr_stage_label.text = "STAGE %02d" % _current_stage()
		_vr_fish_label.text = "FISH %03d" % _fish_count

	var filled: int = clampi(int(fwd * 3.6 / SPEED_PER_SQUARE_KMH), 0, SPEED_SQUARES)
	for i in range(SPEED_SQUARES):
		_speed_squares[i].color = _sq_color(i, i < filled)
		if i < _vr_speed_materials.size():
			_vr_speed_materials[i].albedo_color = _sq_color(i, i < filled)

func reset_stage_counters(distance_left: float = DIST_START) -> void:
	_time_left = TIME_START
	_dist_left = distance_left
	_time_acc = 0.0
	_time_expired_sent = false
	_update_counter_labels()

func _update_counter_labels() -> void:
	if _time_label:
		_time_label.text = "TIME %03d" % _time_left
	if _dist_label:
		_dist_label.text = "DIST %04d" % int(_dist_left)
	if _stage_label:
		_stage_label.text = "STAGE %02d" % _current_stage()
	if _vr_time_label:
		_vr_time_label.text = "TIME %03d" % _time_left
	if _vr_dist_label:
		_vr_dist_label.text = "DIST %04d" % int(_dist_left)
	if _vr_stage_label:
		_vr_stage_label.text = "STAGE %02d" % _current_stage()

func _current_stage() -> int:
	if game_state_manager and "stage" in game_state_manager:
		return int(game_state_manager.stage)
	return 0

func _on_fish_caught() -> void:
	_fish_count = mini(_fish_count + 1, 999)
