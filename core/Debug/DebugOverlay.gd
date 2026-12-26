extends CanvasLayer

const UPDATE_INTERVAL := 0.25

var label: Label
var t := 0.0

func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	var cur := get_tree().current_scene
	if cur != null:
		var root_dbg := cur.get_node_or_null("DebugOverlay")
		if root_dbg != null and root_dbg != self:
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

	var vp_obj := get_viewport()
	var vp := vp_obj.get_viewport_rid()
	var draw_calls := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var objects := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	var tris := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)

	var cam := vp_obj.get_camera_3d()
	var pos := cam.global_position if cam else Vector3.ZERO
	var sc3d := vp_obj.scaling_3d_scale

	label.text = "FPS: %d (%.1f ms) | 3D Scale: %.0f%%\n" % [Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0), sc3d * 100.0]
	label.text += "Draw calls: %d\n" % draw_calls
	label.text += "Objects: %d\n" % objects
	label.text += "Triangles: %s\n" % _fmt(tris)
	label.text += "VRAM: %.1f MB (tekstur %.1f MB)\n" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0]
	label.text += "RAM: %.1f MB\n" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	label.text += "Node: %d\n" % Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	label.text += "Physics: %.2f ms\n" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	label.text += "Posisi: %.0f, %.0f, %.0f\n" % [pos.x, pos.y, pos.z]
	var dnc := get_tree().get_first_node_in_group("day_night_cycle")
	if dnc != null and dnc.has_method("get_clock_string"):
		var paused_str := " [PAUSE]" if not bool(dnc.get("auto_advance")) else ""
		var fog_str := " +KABUT" if bool(dnc.get("extra_fog_boost")) else ""
		var shd_str := "2K-Soft" if bool(dnc.get("use_realtime_shadows")) else "Planar"
		var cl_str: String = dnc.call("get_cloud_label") if dnc.has_method("get_cloud_label") else ""
		label.text += "Waktu: %s (%s)%s%s | Awan: %s | Shadow: %s\n" % [
			dnc.call("get_clock_string"), dnc.call("get_phase_name"), paused_str, fog_str, cl_str, shd_str
		]
		label.text += "[1]Pagi [2]Siang [3]Sore [4]Malam | [C]Awan [F]Kabut [R]Shadow [P]Pause\n"
	label.text += "[F3] sembunyikan"

func _fmt(n: int) -> String:
	if n >= 1000000:
		return "%.2f M" % (n / 1000000.0)
	if n >= 1000:
		return "%.1f K" % (n / 1000.0)
	return str(n)
