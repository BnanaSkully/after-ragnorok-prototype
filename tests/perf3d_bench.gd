extends SceneTree
# How much the 3D view asks of the graphics card: a real island-map game played to
# turn 16 with every hex shown, then the renderer's counters at three camera views
# (the whole map, the default view, close on your city). Prints draw calls, objects,
# triangles (in view and in the shadow pass), video memory, nodes, and the CPU and
# GPU time of a frame. Run with --headless, "frame" is the time scripts and the engine
# take a frame without drawing (what the Monitors tab calls Process). Run before and after a performance change and compare.
# Frame times only mean something on a real graphics card; the counts mean the same anywhere.
# Run: xvfb-run -a -s "-screen 0 1920x1080x24" godot --resolution 1920x1080 --script tests/perf3d_bench.gd
# QUALITY=low|medium|high picks the graphics quality (graphics.gd; default high).
const H := preload("res://tests/helpers.gd")
var m
# Frames to settle and to average over (BENCH_FRAMES; few in the cloud, where a frame takes seconds).
var WARM := 20
var FRAMES := 10

func measure(label: String) -> void:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in WARM: await process_frame
	var cpu := 0.0
	var gpu := 0.0
	var frames := FRAMES
	var t0 := Time.get_ticks_usec()
	for i in frames:
		await process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var wall := (Time.get_ticks_usec() - t0) / 1000.0 / frames
	var v := root.get_viewport()
	var vis := Viewport.RENDER_INFO_TYPE_VISIBLE
	var sh := Viewport.RENDER_INFO_TYPE_SHADOW
	print("%-10s draws %5d (+%5d shadow)  objects %5d (+%5d shadow)  tris %6.2fM (+%6.2fM shadow)  vram %4d MB (tex %4d MB)  nodes %d  cpu %.1f ms  gpu %.1f ms  frame %.0f ms" % [
		label,
		v.get_render_info(vis, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), v.get_render_info(sh, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		v.get_render_info(vis, Viewport.RENDER_INFO_OBJECTS_IN_FRAME), v.get_render_info(sh, Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
		v.get_render_info(vis, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 1e6, v.get_render_info(sh, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 1e6,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), cpu / frames, gpu / frames, wall])

func _initialize() -> void:
	seed(5)
	if OS.get_environment("BENCH_FRAMES") != "":
		FRAMES = int(OS.get_environment("BENCH_FRAMES")); WARM = FRAMES
	GameState.next_map = GameState.MapType.ISLANDS
	var q := OS.get_environment("QUALITY")
	var t0 := Time.get_ticks_msec()
	if q != "":
		Graphics.quality = maxi(0, Graphics.QUALITY_KEYS.find(q)) as Graphics.Quality
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 3: await process_frame
	var s = m.state
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][0]["effects"])
	s.start_landing()
	s.try_land(H.landing_spots(s)[0])
	s.update_sight(); m.refresh()
	m.toggle_3d()
	for i in 5: await process_frame
	print("3D view built in %d ms (load + landing)" % (Time.get_ticks_msec() - t0))
	var guard := 0
	while s.turn < 16 and not s.game_over and guard < 40:
		guard += 1
		H.answer_choices(s)
		s.end_turn()
		if s.has_pending_offer(): s.pending_relation().answer(false)
		H.answer_choices(s)
	for c in s.terrain:
		s.player.explored[c] = true
	s.update_sight()
	var t1 := Time.get_ticks_msec()
	m.refresh()
	await process_frame
	print("turn %d; refresh with the whole map shown took %d ms" % [s.turn, Time.get_ticks_msec() - t1])
	var v = m.view_3d
	if OS.get_environment("BREAKDOWN") != "":
		breakdown(v)
	if OS.get_environment("LOD") != "":
		root.get_viewport().mesh_lod_threshold = float(OS.get_environment("LOD"))
	var last: Vector3 = v.cell_position(Vector2i(HexMap.COLS - 1, HexMap.ROWS - 1))
	v.cam_target = Vector3(last.x * 0.5, 0.0, last.z * 0.5); v.cam_distance = 40.0; v.place_camera()
	await measure("whole map")
	v.cam_target = v.cell_position(s.player.city_pos); v.cam_distance = 22.0; v.place_camera()
	await measure("default")
	v.cam_distance = 9.0; v.place_camera()
	await measure("city")
	if OS.get_environment("S") != "":
		root.get_texture().get_image().save_png(OS.get_environment("S").path_join("perf_city%s.png" % q))
		v.cam_distance = 22.0; v.place_camera()
		for i in 5: await process_frame
		root.get_texture().get_image().save_png(OS.get_environment("S").path_join("perf_default%s.png" % q))
	quit()

# Full-detail triangles by model, to see where they go (BREAKDOWN=1).
func breakdown(v: Node) -> void:
	var by := {}
	for g in v.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var tris := 0
		for i in mi.mesh.get_surface_count():
			var a = mi.mesh.surface_get_arrays(i)
			tris += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] else a[Mesh.ARRAY_VERTEX].size()) / 3
		var p := mi.get_parent()
		var key := str(mi.mesh.resource_path.get_file().get_slice("::", 0))
		while p != v and p != null and key == "":
			if p.scene_file_path != "":
				key = p.scene_file_path.get_file()
			p = p.get_parent()
		if key == "":
			key = "code:" + mi.name.rstrip("0123456789")
		var e: Array = by.get(key, [0, 0])
		by[key] = [e[0] + 1, e[1] + tris]
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a][1] > by[b][1])
	for k in keys.slice(0, 25):
		print("  %-40s x%4d  %7.2fM tris" % [k, by[k][0], by[k][1] / 1e6])
