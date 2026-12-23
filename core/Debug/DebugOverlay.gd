extends CanvasLayer

const UPDATE_INTERVAL := 0.25

var label: Label
var t := 0.0

func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 128
	label = Label.new()
	label.position = Vector2(12, 10)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F3:
		label.visible = not label.visible

func _process(delta: float) -> void:
	t += delta
	if t < UPDATE_INTERVAL or not label.visible:
		return
	t = 0.0

	var vp := get_viewport().get_viewport_rid()
	var draw_calls := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var objects := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	var tris := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)

	var cam := get_viewport().get_camera_3d()
	var pos := cam.global_position if cam else Vector3.ZERO

	label.text = "FPS: %d (%.1f ms)\n" % [Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0)]
	label.text += "Draw calls: %d\n" % draw_calls
	label.text += "Objects: %d\n" % objects
	label.text += "Triangles: %s\n" % _fmt(tris)
	label.text += "VRAM: %.1f MB (tekstur %.1f MB)\n" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0]
	label.text += "RAM: %.1f MB\n" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	label.text += "Node: %d\n" % Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	label.text += "Physics: %.2f ms\n" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	label.text += "Posisi: %.0f, %.0f, %.0f\n" % [pos.x, pos.y, pos.z]
	label.text += "[F3] sembunyikan"

func _fmt(n: int) -> String:
	if n >= 1000000:
		return "%.2f M" % (n / 1000000.0)
	if n >= 1000:
		return "%.1f K" % (n / 1000.0)
	return str(n)
