extends "res://tests/test_base.gd"


class CueAudio extends Audio:
	var tone := AudioStreamWAV.new()

	func _init() -> void:
		super()
		tone.format = AudioStreamWAV.FORMAT_16_BITS
		tone.mix_rate = 22050
		tone.loop_mode = AudioStreamWAV.LOOP_FORWARD
		tone.loop_end = 4096
		var data := PackedByteArray()
		data.resize(8192)
		for i in 4096:
			data.encode_s16(i * 2, 32767)
		tone.data = data

	func _music_stream(key: String) -> AudioStream:
		return tone if key != "" else null


func _initialize() -> void:
	await process_frame
	await _test_flag_music()
	_test_volumes()
	await _test_category_mutes()
	TileDb.ensure_loaded()
	OriginalArt.use(false)
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	for col in range(55, 74):
		arena.set_tile(col, 50, 180)
	var game := Game.new()
	game.fog_of_war = true
	root.add_child(game)
	game.quest_controls = QuestTabletop.new()
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.VS_CPU)
	game.set_physics_process(false)
	game.hazards.set_physics_process(false)
	await process_frame
	_test_edge_audio(game)
	_test_reverse_off_wall(game)
	game.queue_free()
	await process_frame
	_finish()


func _test_flag_music() -> void:
	var was_tabletop := Audio.tabletop
	var was_music: bool = Progress.setting("music", true)
	var volume := AudioServer.get_bus_volume_db(0)
	var muted := AudioServer.is_bus_mute(0)
	Audio.tabletop = true
	var audio := CueAudio.new()
	root.add_child(audio)
	audio._audible = true
	audio.music_on = true
	audio.music("tank")
	_check(is_equal_approx(audio._music.volume_db, -18.0), "ordinary tabletop music keeps its original level")
	audio.once("discovery")
	var sfx := AudioServer.get_bus_index(Audio.SFX_BUS)
	var ducked := AudioServer.get_bus_volume_db(sfx)
	_check(is_equal_approx(audio._music.volume_db, -1.0), "Hallelujah discovery plays near full level")
	audio.music("flag")
	audio._on_music_finished()
	_check(is_equal_approx(audio._music.volume_db, -1.0), "retrieving the flag uses the same clearer cue level")
	audio.music("tank")
	_check(is_equal_approx(audio._music.volume_db, -18.0), "returning to vehicle music restores the original level")
	_check(is_equal_approx(ducked - AudioServer.get_bus_volume_db(sfx), -6.0), "effects duck under the flag cues only")
	audio.once("discovery")
	audio.music("")
	_check(not audio._music.playing and audio._once_key == "", "silence for the victory film cuts off a playing cue")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(sfx), ducked + 6.0), "cutting the cue releases the duck")
	audio.music("flag")
	audio._on_music_finished()
	_check(is_equal_approx(AudioServer.get_bus_volume_db(sfx), ducked + 6.0), "a finished flag cue releases the duck")
	audio.music("tank")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(0), volume) and AudioServer.is_bus_mute(0) == muted,
		"cue gain does not change the user's master volume or mute")
	var effects := AudioServer.get_bus_effect_count(0)
	var another := CueAudio.new()
	root.add_child(another)
	another._audible = true
	another.music_on = true
	another.music("tank")
	_check(AudioServer.get_bus_effect_count(0) == effects, "new matches do not stack peak limiters")
	another._music.stop()
	another.free()
	AudioServer.set_bus_volume_db(0, 0.0)
	AudioServer.set_bus_mute(0, false)
	audio.music("flag")
	var other := AudioStreamPlayer.new()
	root.add_child(other)
	other.stream = audio.tone
	other.play()
	OS.delay_msec(150)
	var peak := AudioServer.get_bus_peak_volume_left_db(0, 0)
	_check(peak > -80.0 and peak <= -0.25, "flag music mixed with another full-scale sound remains below clipping: %s dB" % peak)
	other.stop()
	other.free()
	audio.toggle_music()
	_check(not audio.music_on and not audio._music.playing, "muting music stops the louder flag cue")
	audio.free()
	AudioServer.set_bus_volume_db(0, volume)
	AudioServer.set_bus_mute(0, muted)
	Audio.tabletop = was_tabletop
	Progress.set_setting("music", was_music)
	await Audio.let_go(self)


func _test_volumes() -> void:
	var keys := [Audio.MASTER_VOLUME, Audio.MUSIC_VOLUME, Audio.SFX_VOLUME]
	var saved := keys.map(func(k: String) -> float: return Audio.volume(k))
	var muted := AudioServer.is_bus_mute(0)
	var audio := Audio.new()
	var film := FilmRect.new()
	_check(audio._music.bus == Audio.MUSIC_BUS and film._player.bus == Audio.MUSIC_BUS, "game and film music share the Music level")
	_check(audio._pairs.all(func(pair: Array) -> bool: return pair[0].bus == Audio.SFX_BUS and pair[1].bus == Audio.SFX_BUS),
		"every effect voice uses the Sound Effects level")
	var music := AudioServer.get_bus_index(Audio.MUSIC_BUS)
	var sfx := AudioServer.get_bus_index(Audio.SFX_BUS)
	AudioServer.set_bus_mute(0, true)
	Audio.set_volume(Audio.MUSIC_VOLUME, 0.5)
	Audio.set_volume(Audio.SFX_VOLUME, 1.0)
	Audio.set_volume(Audio.MASTER_VOLUME, 0.25)
	_check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.0625))
		and is_equal_approx(AudioServer.get_bus_volume_db(music), linear_to_db(0.25))
		and is_zero_approx(AudioServer.get_bus_volume_db(sfx)), "the three levels apply independently")
	_check(AudioServer.get_bus_send(music) == &"Master" and AudioServer.get_bus_send(sfx) == &"Master", "Master scales both")
	_check(is_equal_approx(Audio.volume(Audio.MUSIC_VOLUME), 0.5) and is_equal_approx(Audio.volume(Audio.SFX_VOLUME), 1.0),
		"Master does not overwrite the saved Music and Sound Effects levels")
	_check(AudioServer.is_bus_mute(0), "changing levels preserves mute")
	Progress._loaded = false
	Progress._data = {}
	_check(is_equal_approx(Audio.volume(Audio.MASTER_VOLUME), 0.25), "levels persist")
	Audio.set_volume(Audio.SFX_VOLUME, 0.0)
	_check(AudioServer.get_bus_volume_db(sfx) <= Audio.FLOOR_DB, "a level of zero is silent")
	var loud := AudioStreamWAV.new()
	loud.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(2000)
	for i in 1000:
		data.encode_s16(i * 2, 16384)
	loud.data = data
	_check(absf(FilmRect.level_db(loud, -26.0) - (-26.0 - linear_to_db(0.5))) < 0.01, "a loud film is turned down to the target")
	_check(is_zero_approx(FilmRect.level_db(loud, -3.0)), "a quiet film is never boosted")
	audio.free()
	film.free()
	for i in keys.size():
		Audio.set_volume(keys[i], saved[i])
	AudioServer.set_bus_mute(0, muted)


func _test_category_mutes() -> void:
	var was_music: bool = Progress.setting("music", true)
	var was_sound: bool = Progress.setting("sound", true)
	var master_muted := AudioServer.is_bus_mute(0)
	Progress.set_setting("music", true)
	Progress.set_setting("sound", false)
	var audio := CueAudio.new()
	var film := FilmRect.new()
	root.add_child(audio)
	root.add_child(film)
	audio._audible = true
	var music := AudioServer.get_bus_index(Audio.MUSIC_BUS)
	var sfx := AudioServer.get_bus_index(Audio.SFX_BUS)
	audio.music("flag")
	_check(audio.music_on and audio._music.playing and not AudioServer.is_bus_mute(music) and AudioServer.is_bus_mute(sfx),
		"Sound effects off leaves flag and film music on")
	Progress.set_setting("sound", true)
	Progress.set_setting("music", false)
	Audio.apply_volumes()
	_check(not audio._music.playing and AudioServer.is_bus_mute(AudioServer.get_bus_index(film._player.bus))
		and not AudioServer.is_bus_mute(sfx), "Music off silences flag and film live, not effects")
	audio.play("hallelujah")
	_check(not audio._music.playing and audio.mix.voices.is_empty(), "no choir effect stands in for muted flag music")
	Progress.set_setting("music", true)
	Audio.apply_volumes()
	_check(audio._music.playing and not AudioServer.is_bus_mute(music), "Music on resumes the flag music live")
	audio.toggle_music()
	_check(not audio._music.playing and AudioServer.is_bus_mute(music), "the pause menu's toggle mutes film music too")
	audio.toggle_music()
	_check(audio._music.playing and not AudioServer.is_bus_mute(music), "and restores it")
	_check(AudioServer.is_bus_mute(0) == master_muted, "category switches leave the master mute alone")
	audio._music.stop()
	audio.free()
	film.free()
	Progress.set_setting("music", was_music)
	Progress.set_setting("sound", was_sound)
	Audio.apply_volumes()
	await Audio.let_go(self)


func _test_edge_audio(game: Game) -> void:
	var seat: Game.Seat = game.seats[0]
	game.deploy(seat, "helicopter")
	var v := seat.vehicle
	v.rising = 0.0
	for off: Vector2 in [Vector2(MapWorld.HALF + 20.0, 0.0), Vector2(-MapWorld.HALF - 20.0, 0.0),
			Vector2(0.0, MapWorld.HALF + 39.0), Vector2(0.0, -MapWorld.HALF - 39.0)]:
		v.x = off.x
		v.z = off.y
		_check(Audio.allows_position(v.sound_at()), "sounds play out over the sea off the map at %s" % off)
	_check(not Audio.allows_position(MapWorld.to_3d(40.0, 40.0)), "unexplored ground on the map stays silent")


func _test_reverse_off_wall(game: Game) -> void:
	var wall := game.world.cell_center(64, 50)
	for kind: String in ["tank", "asv", "jeep"]:
		var v := Vehicle.new()
		v.setup(kind, 0, game.world, game.vehicle_stats[kind], wall - Vector2(0.0, 9.0))
		game.add_child(v)
		v.rising = 0.0
		v.fuel = 100.0
		var head := Transform3D(Basis.IDENTITY, Vector3(0.0, 100.0, 100.0))
		v.heading = 0.0
		for i in 240:
			v.tick(1.0 / 60.0, {"throttle": 1.0})
		var nosed := v.z
		_check(nosed < wall.y and wall.y - nosed < 8.0, "%s noses into the wall (%.2f short)" % [kind, wall.y - nosed])
		# The stick pointing straight behind the vehicle, whatever the room's axes make of it.
		var at := MapWorld.to_3d(v.x, v.z)
		var behind := MapWorld.to_3d(-sin(v.heading), -cos(v.heading))
		var away := ((at - head.origin) * Vector3(1, 0, 1)).normalized()
		var stick := Vector2(behind.dot(away.cross(Vector3.UP)), behind.dot(away)).normalized()
		var reversed := false
		for i in 120:
			var input := QuestTabletop.drive_toward(stick, head, MapWorld.to_3d(v.x, v.z), Basis.IDENTITY, v.heading, kind, reversed)
			reversed = input["throttle"] < 0.0
			v.tick(1.0 / 60.0, input)
		_check(reversed and v.z < nosed - 3.0, "%s backs away from the wall (%.2f)" % [kind, nosed - v.z])
		var before := v.heading
		for i in 30:
			v.tick(1.0 / 60.0, {"steer": 1.0})
		_check(absf(angle_difference(before, v.heading)) > 0.3, "%s can turn once backed off" % kind)
		v.queue_free()
