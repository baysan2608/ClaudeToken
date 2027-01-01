class_name CaptureTools
extends RefCounted
## Developer capture helpers, active only with command-line flags (after `--`):
##   --cam=px,py,pz,lx,ly,lz[,fov]   fixed camera (position, look-at point)
##   --cam=orbit:who,dist,height,deg_per_s[,start_deg][,fov]   orbit "player" or "opponent"
##   --nohud                          hide HUD and touch UI
##   --shots=dir,n                    save every n-th drawn frame at the full window size as dir/frame_NNN.jpg
##   --film=a-b,c-d                   draw only these seconds; the rest is played without a picture (a film of chosen moments, quickly)
##   --pulse=s                        draw one picture every s seconds (an overview of a long run)
##   --stats                          print draw calls / primitives / video memory at exit
## Used by tools/scripts/capture.sh. Never changes the simulation.

var fixed := false
var orbit := ""
var nohud := false
var stats := false
var shots_dir := ""
var shots_every := 1
var film := PackedVector2Array()
var pulse := 0.0
var _shot_frames := 0
var _p := PackedFloat64Array()
var _t := 0.0
static var now := 0.0                  # the same for whoever else asks: seconds of the recording
var _frames := 0
var _draws := 0.0
var _draws_max := 0.0
var _prims := 0.0
var _prims_max := 0.0


static func from_args() -> CaptureTools:
	var c := CaptureTools.new()
	var used := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cam=orbit:"):
			var parts := a.substr(12).split(",")
			c.orbit = parts[0]
			for k in range(1, parts.size()):
				c._p.append(float(parts[k]))
			used = true
		elif a.begins_with("--cam="):
			for s in a.substr(6).split(","):
				c._p.append(float(s))
			c.fixed = c._p.size() >= 6
			used = true
		elif a == "--nohud":
			c.nohud = true
			used = true
		elif a.begins_with("--shots="):
			var v := a.substr(8)
			c.shots_dir = v.get_slice(",", 0)
			c.shots_every = maxi(1, int(v.get_slice(",", 1)))
			RenderingServer.frame_post_draw.connect(c._save_frame)
			used = true
		elif a.begins_with("--film="):
			for part in a.substr(7).split(","):
				c.film.append(Vector2(float(part.get_slice("-", 0)), float(part.get_slice("-", 1))))
			used = true
		elif a.begins_with("--pulse="):
			c.pulse = float(a.substr(8))
			used = true
		elif a == "--stats":
			c.stats = true
			used = true
	return c if used else null


func apply(g: Game, dt: float) -> void:
	_t += dt
	now = _t
	if not film.is_empty() or pulse > 0.0:
		var on := pulse > 0.0 and floori((_t + 0.001) / pulse) != floori((_t - dt + 0.001) / pulse)
		for w in film:
			on = on or _t >= w.x and _t < w.y
		draw_window(on)
	if nohud:
		g.hud.visible = false
		for c in g.hub.get_children():
			if c is CanvasLayer:
				(c as CanvasLayer).visible = false
	var cam := g.cam.cam
	if fixed:
		cam.global_transform = Transform3D(Basis.IDENTITY, Vector3(_p[0], _p[1], _p[2])).looking_at(Vector3(_p[3], _p[4], _p[5]), Vector3.UP)
		if _p.size() > 6:
			cam.fov = _p[6]
	elif orbit != "":
		var a: ActorState = g.opponent if orbit == "opponent" and g.opponent else g.player
		var fv: Node3D = g.fighters[a.id]
		var c := fv.global_position + Vector3(0, 1.0, 0)
		var ang := deg_to_rad((_p[3] if _p.size() > 3 else 0.0) + _p[2] * _t) + a.facing
		var pos := c + Vector3(sin(ang) * _p[0], _p[1] - 1.0, cos(ang) * _p[0])
		cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(c, Vector3.UP)
		if _p.size() > 4:
			cam.fov = _p[4]
	if stats:
		_frames += 1
		var d := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var n := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		_draws += d
		_prims += n
		_draws_max = maxf(_draws_max, d)
		_prims_max = maxf(_prims_max, n)


## Stops or starts the drawing of the window. `render_loop_enabled` alone does not stop it: the engine (4.7) goes on drawing, unseen, as
## long as it has resources to process, which here was every frame. Without its viewport such a frame costs next to nothing.
static func draw_window(on: bool) -> void:
	if RenderingServer.render_loop_enabled == on:
		return                      # the engine complains about a viewport switched on twice
	RenderingServer.render_loop_enabled = on
	RenderingServer.viewport_set_active((Engine.get_main_loop() as SceneTree).root.get_viewport_rid(), on)


func _save_frame() -> void:
	if not RenderingServer.render_loop_enabled:
		return
	_shot_frames += 1
	if _shot_frames % shots_every != 0:
		return
	var img := (Engine.get_main_loop() as SceneTree).root.get_texture().get_image()
	var file := "frame_%03d" % (_shot_frames / shots_every) if film.is_empty() else "t_%07.3f" % _t    # tools/film picks by the time
	img.save_jpg("%s/%s.jpg" % [shots_dir, file], 0.93)


func report() -> void:
	if not stats or _frames == 0:
		return
	var mb := 1.0 / 1048576.0
	print("[stats] frames %d  draw calls avg %.0f max %.0f  primitives avg %.0fk max %.0fk  texture mem %.1f MB  buffer mem %.1f MB" % [
		_frames, _draws / _frames, _draws_max, _prims / _frames / 1000.0, _prims_max / 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) * mb,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) * mb])
