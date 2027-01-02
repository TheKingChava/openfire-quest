## The intro (`Intro`) on a made-up disc (`disc_fixture.gd`) that has one still and the title film: only those parts
## play, in the original's order, each with its fades, then it ends by itself; buttons and touch skip immediately.
## The desktop setting and a copy without an intro turn it off.
##   Godot --headless --path . --fixed-fps 60 -s tests/intro_test.gd
extends "res://tests/test_base.gd"

const Fixture := preload("res://tests/disc_fixture.gd")

class BootMain extends "res://scripts/main.gd":
	var titles := 0

	func _ready() -> void:
		pass

	func _show_title() -> void:
		titles += 1


var _dir := ProjectSettings.globalize_path("res://.intro-test")


func _initialize() -> void:
	OriginalImport._remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir.path_join("data"))
	var real_data := OS.get_environment("OPENFIRE_TEST_MEDIA")
	if real_data != "":
		GamePaths.data_override = real_data
		GamePaths.dev_media = false
		GamePaths.refresh()
		if FilmRect.available(Intro.dir().path_join("rf")):
			var title_film := Intro.dir().path_join("rf")
			var image := Image.new()
			_check(image.load_jpg_from_buffer(FileAccess.get_file_as_bytes(title_film.path_join("0001.jpg"))) == OK,
				"the imported title film's first frame decodes")
			_check(Audio._read_wav(FileAccess.get_file_as_bytes(title_film.path_join("audio.wav"))) != null,
				"the imported title film's soundtrack decodes")
	GamePaths.data_override = _dir.path_join("data")
	GamePaths.dev_media = false
	GamePaths.refresh()
	_run.call_deferred()


func _run() -> void:
	_check(not Intro.available() and not Intro.wanted(), "no files: no intro")
	var main := BootMain.new()
	root.add_child(main)
	var tabletop := QuestTabletop.new()
	tabletop.left_controller = XRController3D.new()
	tabletop.right_controller = XRController3D.new()
	tabletop.add_child(tabletop.left_controller)
	tabletop.add_child(tabletop.right_controller)
	main._quest_tabletop = tabletop
	main._show_boot_title()
	_check(main.titles == 1, "missing media goes straight to the Quest menu")
	var disc := Fixture.write_folder(_dir.path_join("disc"))
	var reader := DiscReader.open(disc)
	_check(OriginalImport.new(reader, disc).run(), "the made-up disc is read")
	reader.close()
	GamePaths.refresh()
	_check(Intro.parts().map(func(p: Array) -> String: return p[0]) == ["silent", "rf"], "only the parts this copy has, in order")
	_check(Intro.wanted(), "it plays unless turned off")
	Progress.set_setting(Intro.SKIP_SETTING, true)
	_check(not Intro.wanted(), "Configure's Skip turns it off")
	main._show_boot_title()
	var boot_intro: Intro
	for child in main.get_children():
		if child is Intro:
			boot_intro = child
	_check(boot_intro != null and main.titles == 1, "Quest boot plays despite an old Skip setting")
	if boot_intro:
		tabletop.right_controller.button_pressed.emit("view_mode")
		_check(main.titles == 2, "Quest controller skip opens the mission menu")
	main._quest_tabletop = null
	main._show_boot_title()
	_check(main.titles == 3, "desktop retains the explicit Skip setting")
	main._ui.free()
	main._lobby.free()
	main.queue_free()
	tabletop.free()
	Progress.set_setting(Intro.SKIP_SETTING, false)

	var was_sound: bool = Progress.setting("sound", true)
	Progress.set_setting("sound", false)
	# Left alone: 0.5 s black, the still's 0.5 + 2.5 + 0.5 s, the film's two frames.
	var ended := [false]
	var intro := _open(ended)
	var frames := 0
	var still_lit := 0
	var film_seen := false
	var film_heard := false
	var lit_size := Vector2.ZERO
	while not ended[0] and frames < 600:
		await process_frame
		frames += 1
		if is_instance_valid(intro) and not ended[0]:
			if intro._still.visible and intro._stage.modulate == Color.WHITE:
				still_lit += 1
			lit_size = lit_size.max(intro._still.size)
			film_seen = film_seen or (intro._film.size == intro._stage.size and intro._film.visible and intro._film.texture != null)
			film_heard = film_heard or (intro._film._player.stream != null and intro._film._player.bus == Audio.MUSIC_BUS)
	_check(absi(frames - 249) <= 8, "it ends by itself after 4.1 s (%d frames)" % frames)
	_check(absi(still_lit - 151) <= 3, "the still is fully lit for 2.5 s (%d frames)" % still_lit)
	_check(lit_size.x >= 100.0 and lit_size.y >= 100.0, "the still fills the screen (%s)" % lit_size)
	_check(film_seen, "the title film plays, as large")
	_check(film_heard, "with Sound effects off the film keeps its soundtrack, on the Music bus")
	Progress.set_setting("sound", was_sound)
	await process_frame
	_check(not is_instance_valid(intro), "and it is gone")

	var skipped_film := [false]
	var playing := _open(skipped_film)
	playing._next()
	playing._next()
	_check(playing._film._playing, "the film is playing before a skip")
	playing._on_controller_button("back")
	_check(skipped_film[0] and not playing._film._playing and not playing._film._player.playing,
		"skipping stops film and soundtrack immediately")

	var alt := InputEventKey.new()
	alt.keycode = KEY_ALT
	alt.pressed = true
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	var axis := InputEventJoypadMotion.new()
	axis.axis_value = 0.8
	for e: InputEvent in [key, alt, click, touch, pad, axis]:
		_check(await _skips(e), "%s skips it" % e.as_text())
	var released := InputEventKey.new()
	released.keycode = KEY_SPACE
	released.pressed = false
	_check(not await _skips(released), "a release doesn't skip")
	axis.axis_value = 0.05
	_check(not await _skips(axis), "stick drift doesn't skip")

	var ended_by_xr := [false]
	var intro_xr := _open(ended_by_xr)
	var controller := XRController3D.new()
	root.add_child(controller)
	intro_xr.watch_controllers([controller])
	controller.button_pressed.emit("view_mode")
	_check(ended_by_xr[0], "an XR controller button skips immediately")
	controller.queue_free()

	GamePaths.data_override = ""
	GamePaths.dev_media = true
	GamePaths.refresh()
	OriginalImport._remove_tree(_dir)
	await process_frame
	_finish()


func _open(ended: Array) -> Intro:
	var intro := Intro.new()
	intro.finished.connect(func() -> void: ended[0] = true)
	root.add_child(intro)
	return intro


func _skips(event: InputEvent) -> bool:
	var ended := [false]
	var intro := _open(ended)
	await process_frame
	root.push_input(event)
	var immediate: bool = ended[0]
	if not ended[0]:
		intro.queue_free()
	return immediate
