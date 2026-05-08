extends Node

const XR_VIEWPORT_SCALE: float = 1.5

@export var fallback_camera_path: NodePath = ^"Camera3D"
@export var xr_origin_path: NodePath = ^"XROrigin3D"

func _ready() -> void:
	var fallback_camera := get_node_or_null(fallback_camera_path) as Camera3D
	var xr_origin := get_node_or_null(xr_origin_path) as XROrigin3D
	print("XR_BOOT: os=%s interfaces=%s" % [OS.get_name(), XRServer.get_interfaces()])
	if OS.get_name() != "Android":
		if fallback_camera:
			fallback_camera.current = true
		if xr_origin:
			xr_origin.current = false
		print("XR_BOOT: desktop fallback camera enabled")
		return 
	var xr_interface := XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.initialize():
		var openxr := xr_interface as OpenXRInterface
		if openxr:
			openxr.set_render_target_size_multiplier(XR_VIEWPORT_SCALE)
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 90
		if fallback_camera:
			fallback_camera.current = false
		if xr_origin: 
			xr_origin.current = true
		print("XR_BOOT: OpenXR initialized, viewport XR enabled, scale=%.2f" % XR_VIEWPORT_SCALE)
	else:
		if fallback_camera:
			fallback_camera.current = true
		if xr_origin:
			xr_origin.current = false
		print("XR_BOOT: OpenXR unavailable, fallback camera enabled")
		push_warning("OpenXR no disponible; usando Camera3D normal.")
