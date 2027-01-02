## Rendered Original gameplay with real audio; never use --headless or --fixed-fps.
extends SceneTree

const Reference = preload("res://tests/collision_optimization_test.gd")

class SampleGame extends Game:
	var baseline := false
	var measuring := false
	var samples: Array[float] = []
	var ticks := 0

	func _build_environment() -> void:
		terrain.batched = true
		if baseline:
			world._rect_solids.clear()
		super._build_environment()

	func _physics_process(dt: float) -> void:
		var start := Time.get_ticks_usec()
		super._physics_process(dt)
		if measuring:
			samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
			ticks += 1

var duration := 30.0
var warmup := 15.0
var players := 2
var baseline := false


func _initialize() -> void:
	call_deferred("_run")


func percentile(samples: Array[float], fraction: float) -> float:
	return samples[mini(samples.size() - 1, ceili(samples.size() * fraction) - 1)] if not samples.is_empty() else 0.0


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Normal-game gate requires rendering and a real audio driver.")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--players="):
			players = int(arg.get_slice("=", 1))
		if arg.begins_with("--duration="):
			duration = float(arg.get_slice("=", 1))
		baseline = baseline or arg == "--baseline"
	if players not in [1, 2, 4] or duration <= 0:
		push_error("Use one, two or four players and a positive measurement duration.")
		quit(1)
		return
	GamePaths.refresh()
	OriginalArt.forced = OriginalArt.ORIGINAL
	if not OriginalArt.prepare() or not OriginalArt.use(true) or not GamePaths.has_media():
		push_error("Original imported PC graphics and audio are required; no replacement fallback.")
		quit(1)
		return
	Progress.set_setting("sound", true)
	Progress.set_setting("music", true)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	seed(23)
	var game := SampleGame.new()
	game.baseline = baseline
	if baseline:
		game.world = Reference.ReferenceWorld.new()
	root.add_child(game)
	game.set_physics_process(false)
	var map := MapGenerator.generate(23, 1 if players == 1 else 2, {"size": MapGenerator.Size.MEDIUM, "players": maxi(players, 2)})
	var mode := Game.Mode.SOLO if players == 1 else (Game.Mode.VS_CPU if players == 2 else Game.Mode.HOST)
	if not game.start({"id": "profile:normal", "name": "Normal Medium", "rfm": map}, mode):
		quit(1)
		return
	if game.seats.size() != players:
		push_error("The benchmark map must have the exact requested normal-game roster.")
		quit(1)
		return
	for seat in game.seats:
		seat.ai = AiPlayer.new(game, seat, 1)
		seat.ai.prepare()
	var view := game.seats[0].view
	view.viewport.scaling_3d_scale = 1.0
	view.viewport.msaa_3d = Viewport.MSAA_2X
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var rect := game.world.land_rect().grow(3)
	var center := game.world.cell_center(rect.position.x + rect.size.x / 2, rect.position.y + rect.size.y / 2)
	camera.position = MapWorld.to_3d(center.x, center.y, 400)
	camera.rotation.x = -PI * 0.5
	camera.size = maxf(rect.size.y * MapWorld.TILE, rect.size.x * MapWorld.TILE * 0.65)
	camera.far = 1500
	view.viewport.add_child(camera)
	camera.current = true
	var rid := view.viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	game.audio._ensure_peak_limit()
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.5
	var effect_index := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	var frames: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var audio_samples := 0
	var energy := 0.0
	var peak := 0.0
	var silence := 0.0
	var longest_silence := 0.0
	var max_live := 0
	var max_draws := 0
	game.set_physics_process(true)
	var started := Time.get_ticks_usec()
	var last := started
	var discarded := 0
	while float(Time.get_ticks_usec() - started) / 1e6 < warmup + duration:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var sound := capture.get_buffer(capture.get_frames_available())
		if float(now - started) / 1e6 < warmup:
			last = now
			discarded = capture.get_discarded_frames()
			continue
		game.measuring = true
		frames.append(float(now - last) / 1000.0)
		last = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		max_draws = maxi(max_draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var live := 0
		for seat in game.seats:
			if seat.vehicle and not seat.vehicle.is_destroyed():
				live += 1
		max_live = maxi(max_live, live)
		var chunk_energy := 0.0
		for sample: Vector2 in sound:
			chunk_energy += sample.length_squared()
			peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		energy += chunk_energy
		audio_samples += sound.size()
		if not sound.is_empty():
			silence = silence + float(sound.size()) / AudioServer.get_mix_rate() if chunk_energy / sound.size() < 1e-8 else 0.0
			longest_silence = maxf(longest_silence, silence)
	frames.sort()
	cpu.sort()
	gpu.sort()
	game.samples.sort()
	var tail_count := maxi(1, ceili(frames.size() * 0.01))
	var tail := 0.0
	for i in range(frames.size() - tail_count, frames.size()):
		tail += frames[i]
	var low := 1000.0 * tail_count / maxf(tail, 0.001)
	var audio_seconds := float(audio_samples) / AudioServer.get_mix_rate()
	var gate := percentile(frames, 0.95) <= 16.7 and low >= 55 and max_live == players \
		and game.ticks >= duration * 60 * 0.95 and audio_seconds >= duration * 0.9 \
		and energy > 0 and longest_silence <= 0.1 and capture.get_discarded_frames() == discarded
	print("NORMAL_GAME ", JSON.stringify({"host_cpu": OS.get_processor_name(), "host_gpu": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "audio_output": AudioServer.output_device,
		"graphics": "Original", "window": str(root.size), "viewport": str(view.viewport.size), "render_scale": 1, "msaa": "2x",
		"terrain_batch": TerrainView.BATCH, "baseline": baseline, "players": players, "map": "Medium", "seed": 23,
		"seconds": duration, "warmup_seconds": warmup, "frames": frames.size(), "max_live": max_live,
		"frame_p50_ms": percentile(frames, 0.5), "frame_p95_ms": percentile(frames, 0.95),
		"frame_p99_ms": percentile(frames, 0.99), "frame_max_ms": frames.back(), "one_percent_low_fps": low,
		"physics_p95_ms": percentile(game.samples, 0.95), "physics_ticks": game.ticks,
		"render_cpu_p95_ms": percentile(cpu, 0.95), "render_gpu_p95_ms": percentile(gpu, 0.95), "max_draw_calls": max_draws,
		"audio_seconds": audio_seconds, "audio_rms": sqrt(energy / maxf(audio_samples * 2, 1)), "audio_peak": peak,
		"audio_longest_silence_seconds": longest_silence, "audio_discarded_frames": capture.get_discarded_frames() - discarded,
		"result": game.result, "gate": gate, "fixture": "normal native AI automates human seats; finite lives, actual damage/spawns/flags/audio; Quest-compatible terrain batching, wide overview"}))
	AudioServer.remove_bus_effect(0, effect_index)
	quit(0 if gate else 1)
