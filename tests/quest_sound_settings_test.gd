extends "res://tests/test_base.gd"


func _initialize() -> void:
	var saved := {}
	for key in [Audio.MASTER_VOLUME, Audio.MUSIC_VOLUME, Audio.SFX_VOLUME, "music", "sound"]:
		saved[key] = Progress.setting(key, true if key in ["music", "sound"] else 1.0)
	var main: Node = load("res://scripts/main.gd").new()
	root.add_child(main)
	await process_frame
	main._show_settings("sound")
	var sliders: Array = main._screen.find_children("*", "HSlider", true, false)
	_check(sliders.size() == 3, "Sound settings contain exactly three volume sliders")
	var master: HSlider = main._screen.find_child(Audio.MASTER_VOLUME, true, false)
	var music: HSlider = main._screen.find_child(Audio.MUSIC_VOLUME, true, false)
	var effects: HSlider = main._screen.find_child(Audio.SFX_VOLUME, true, false)
	music.value = 0.6
	effects.value = 0.4
	master.value = 0.35
	_check(is_equal_approx(Audio.volume(Audio.MASTER_VOLUME), 0.35)
		and is_equal_approx(Audio.volume(Audio.MUSIC_VOLUME), 0.6)
		and is_equal_approx(Audio.volume(Audio.SFX_VOLUME), 0.4),
		"Master changes do not overwrite independently saved category levels")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.35 * 0.35)),
		"Master slider applies to the live master bus")
	var chips: Array = main._screen.find_children("*", "Chip", true, false)
	for chip: Chip in chips:
		if chip.get_meta("focus_key", "") in ["music:1", "sound:1"]:
			chip.pressed.emit()
	music.value = 0.7
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(Audio.MUSIC_BUS))
		and AudioServer.is_bus_mute(AudioServer.get_bus_index(Audio.SFX_BUS)),
		"volume changes preserve independently selected category mutes")
	for chip: Chip in chips:
		if chip.get_meta("focus_key", "") == "music:0":
			chip.pressed.emit()
	_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index(Audio.MUSIC_BUS))
		and AudioServer.is_bus_mute(AudioServer.get_bus_index(Audio.SFX_BUS)),
		"enabling Music does not enable Sound Effects")
	main._show_settings("sound")
	music = main._screen.find_child(Audio.MUSIC_VOLUME, true, false)
	effects = main._screen.find_child(Audio.SFX_VOLUME, true, false)
	_check(is_equal_approx(music.value, 0.7) and is_equal_approx(effects.value, 0.4),
		"reopening settings retains both volume levels")
	for key: String in saved:
		Progress.set_setting(key, saved[key])
	Audio.apply_volumes()
	main.queue_free()
	await process_frame
	_finish()
