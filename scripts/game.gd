## A match for one or two players: motor pool → drive out → bring the enemy flag home in the jeep.
## Rules follow the web remake (`src/game/Game.ts`): each team's flag hides in a random flag building of that team,
## shows once the building is damaged, only an enemy jeep can carry it, it drops on the jeep's wreck, and driving
## it into your own bunker wins. Running out of vehicles loses.
##
## Modes: SOLO (one seat), HOTSEAT (two seats, split screen, one keyboard), HOST (two seats, seat 1 driven over the
## network), CLIENT (draws the host's snapshots, and drives its own vehicle ahead of them: `_predict_own`) and VS_CPU
## (two seats, seat 1 driven by `AiPlayer`; full screen for the person).
class_name Game
extends Node3D

signal exit_to_menu
## The player chose Continue after a win: back to the map selector with the next map.
signal continue_requested
## CONFIGURE on the pause menu: open the settings over the paused match (the pause stays up underneath, layer 20).
## While nothing is connected the plate is greyed out.
signal configure_requested
## HALL OF FAME on the result screen. While nothing is connected the plate is greyed out.
signal hall_of_fame_requested

enum Mode { SOLO, HOTSEAT, HOST, CLIENT, VS_CPU }
enum State { POOL, LAUNCHING, DRIVING, DEAD, LOWERING }

const KINDS := ["jeep", "helicopter", "tank", "asv"]
const FLAG_PICKUP_DIST := MapWorld.TILE * 0.75
const PAD_ENTER_DIST := 1.8
const PAD_ARM_DIST := 6.0
## How far past the depot tile a vehicle's centre may be and still count as on the pad (its nose on the stripes).
const DEPOT_REACH := 1.8
const DEPOT_RATE := 30.0
## Death sequence (web `Game.ts`): the wreck plays out for 120 ticks (helicopter 200), then the skull screen;
## the laugh 80 ticks into it, back to the motor pool 280 ticks in.
const DEATH_SEQ_START := 120.0 / 60.0
const DEATH_SEQ_START_HELI := 200.0 / 60.0
const DEATH_LAUGH := 80.0 / 60.0
const DEATH_TO_POOL := 280.0 / 60.0
## Down the lift (`sub_438040` → `sub_437EF0`): the vehicle sinks 0.3 px a tick (`Vehicle.LOWER_TIME`). On the tick it
## is past 16 px down, the 55th, the view starts its fade to black (`sub_40C500`: 4587 / 0x10000 a tick), and as it goes
## black, on the 69th, the motor pool takes over (`sub_40C400`), fading in in turn (`MotorPool.LIGHT_STEP`).
const LOWER_FADE_TICK := 55
const LOWER_POOL_TICK := 69
const GRENADE_RANGE := 7.65
const SNAPSHOT_EVERY := 2
## Host: the guest's inputs kept waiting at most (`_guest_input`), and how often what has only been waiting is let go.
const INPUT_BACKLOG := 8
const INPUT_SPARE_TICKS := 60
## Guest: unanswered inputs kept (two seconds' worth; a line that slow has dropped the match already).
const INPUT_LOG := 120
## Half a second without word from the other side and neither goes on alone: the guest stops driving its vehicle
## ahead (`_predictable`) and shows it where the host last had it, and the host lets go of the guest's controls
## (`_guest_input`), so a vehicle whose player has dropped off the line rolls to a stop.
const SILENCE_TICKS := 30
## Guest: a vehicle it only draws is carried on from its snapshot by at most this many ticks (`Vehicle.apply_state`).
const AHEAD_TICKS := 6.0
## Guest: a correction further than this is shown at once, not eased in (the vehicle was put somewhere else).
const SNAP_DISTANCE := MapWorld.TILE * 2.0
## Destroyed-vehicle objects go away 720 ticks after they are created (`sub_41B750`), whether or not the player has
## redeployed; a drowned vehicle leaves no wreck at all (web `Game.ts`). Until then wrecks block like vehicles.
const WRECK_LIFE := 720.0 / 60.0


class Seat:
	var slot := 0
	var team := 0
	var suspended := false
	var lives := {}
	## In a team match, a launch reserves one vehicle until it is lost or returned.
	var fleet_reserved := false
	var vehicle: Vehicle
	var state := State.POOL
	var pad := Vector2.ZERO
	var has_pad := true
	var pad_armed := false
	var sel := 0
	var bindings := {}
	var view: PlayerView
	var local := true
	var input := {}
	var pool_msg := ""
	var deploys := 0
	## Vehicle kinds deployed this match (Combined Arms achievement).
	var kinds_used := {}
	var moved_flag := false  # carried our own flag somewhere and dropped it (Moving Day)
	var name := ""
	var launch_kind := ""
	## Ticks of the bay's lift script run since the pick (`MotorPool.launch_plan`).
	var launch_tick := 0
	## The motor pool's light since it last showed (`MotorPool.LIGHT_STEP`): it takes a pick only at `MotorPool.LIT`.
	var pool_light := 0
	## Ticks down the lift (`LOWER_FADE_TICK`).
	var lower_tick := 0
	var lost := 0
	var structures := 0
	var start_lives := {}
	var dead_elapsed := 0.0
	var dead_kind := ""
	var stuck := 0.0
	var unstick := 0.0
	var refill_clock := 0.0
	var fire_held := false
	var gamepad := -1  # gamepad device for this player, −1 none
	var drop_held := false
	var drop_cooldown := 0.0
	var beacon_locked := false
	## Three or four sides: this one is out of the match (no vehicles left, or its player left).
	var out := false
	## Computer-driven seat (Versus computer), else null.
	var ai: AiPlayer
	## Host, the guest's seat: its inputs waiting their turn, as [number, input] (`net_input`, `_guest_input`), and
	## the number of the last one its vehicle was driven with, which goes back in the snapshots.
	var input_queue: Array = []
	var input_ack := 0
	var input_silence := 0  # ticks since an input last came
	## The fewest inputs left waiting after a tick's own was taken, over the last `input_spare_ticks` ticks.
	var input_spare := 0
	var input_spare_ticks := 0


var mode := Mode.SOLO
var map_entry: Dictionary
var rfm: RfmMap
var world := MapWorld.new()
var terrain := TerrainView.new()
## The day-night cycle, when the player has it on (`set_daylight`): null in plain daylight.
var daylight: Daylight
## The second of the day at which the Original graphics put the cycle out, for when it comes back (`relook`).
var _hour := 0.0
var _sun: DirectionalLight3D
var _environment: Environment
var _snow: Array[Snowfall] = []
var fx := Fx.new()
var projectiles := Projectiles.new()
var turrets := Turrets.new()
var troops := Troops.new()
var hazards := Hazards.new()
var audio := Audio.new()
var vehicle_stats: Dictionary
var seats: Array[Seat] = []
var flags: Array[Dictionary] = []
var result := -1  # winning team, -1 while playing
var online_round := 0
var round_closed := false
var online_waiting: Array[int] = []
var online_recovering := false
var online_suspended := false
var wrecks: Array[Vehicle] = []
var autoplay := false
## Non-null only in the standalone Quest build; the same simulation consumes its controller input.
var quest_controls: QuestTabletop
## How far the tabletop's sea reaches past the islands, in tiles.
const TABLETOP_SEA_TILES := 1
## Hide unexplored terrain without drawing visible fog or clouds.
const TABLETOP_FOG := true
## The match setting (`Progress` "fog_of_war", the host's online), set before `start`.
var fog_of_war := false
var _fog: FogOfWar
## Player names by seat (set by the menu before `start`).
var names: Array = ["Player 1", "Player 2"]
## Online guest: which seat is this player's (set before `start`).
var local_slot := 1
## Online host, three or four players: each guest's peer id -> seat slot.
var peer_slots := {}
## Seat IDs remain distinct; teammates share ownership and the same palette pick.
var player_teams: Array = []
var war: WarRuntime


func team_match() -> bool:
	return player_teams.size() == 4


func same_team(a: int, b: int) -> bool:
	return a == b or (team_match() and a >= 0 and b >= 0 and a < 4 and b < 4 and player_teams[a] == player_teams[b])


func flag_team(player: int) -> int:
	return player_teams.find(player_teams[player]) if team_match() else player


func team_title(player: int) -> String:
	return "Team A" if player_teams[player] == 0 else "Team B"
## "flag" (default) attacks the enemy flag building; "home" drives out and back into the bunker.
var autoplay_mode := "flag"
## Versus computer: 0 easy, 1 normal, 2 hard.
var ai_difficulty := 1
## Ceasefire (a house rule from the original's two-player games, set by the menu before `start`): for this long
## after the start neither side can hurt the other. Turrets hold fire, rounds pass through enemy vehicles and burst
## harmlessly on enemy structures, mines wait, and an enemy flag can't be picked up. Time to lay mines, move your
## flag to a better place, scout. 0 = none.
var ceasefire_sec := 0.0
var ceasefire_left := 0.0
var _quest_ceasefire: Label3D
## Host: the client is connected and has its scene built.
var net_ready := false
## Online, the host's follow camera pick, for both players (`FollowCamera.match_style`): the guest gets it with the
## match (`Main.net_begin`) and again whenever the host changes it (`net_camera`), since an easier camera on one side
## would make the match uneven. "" elsewhere: each view goes by the player's own pick.
var camera_style := ""
var _camera_sent := ""
var _ui := CanvasLayer.new()
var _frame := 0
var _client_snapshot: Dictionary = {}
var _war_chunks := {}
var _war_chunk_frame := -1
var _war_chunk_count := 0
var _war_chunk_raw_size := 0
const WAR_SNAPSHOT_CHUNK := 900
## Guest: how many snapshots have come, and how many of them `_client_frame` has taken up.
var _snapshots := 0
var _snapshots_seen := 0
## Guest: the host's tick count less ours, by the snapshots that arrived quickest (`_client_frame`), and how many
## ticks ago the last snapshot came.
var _tick_lead := -INF
var _snapshot_age := 0
## Guest: the inputs sent that the host hasn't answered for yet, as [number, input], oldest first; the last number
## given; and the buttons of the last input the host did answer for.
var _input_log: Array = []
var _input_seq := 0
var _acked_input := {}
## A guest drives its own vehicle at once and takes the host's corrections (`_predict_own`). Off (`--no-predict`), it
## only draws what the host sends, a round trip behind the controls.
static var predict_guest := true
## A stand-in for the keys of this computer's player (the tests): Callable(seat) -> input.
var input_source := Callable()
## What `_predict_own` last did, for the tests: the correction it took this tick (wu) and how many inputs it replayed.
var last_correction := 0.0
var last_replayed := 0
## Online over a slow line, on one machine (`--net-lag=<ms>[,<jitter ms>[,<loss %>]]`): what comes in waits this long
## one way, give or take the jitter, and this share of the inputs and snapshots never arrives (`_late`).
static var net_lag_ms := 0.0
static var net_jitter_ms := 0.0
static var net_loss := 0.0
var _late_calls: Array = []  # [the tick it is due, Callable], in the order they came
var _late_last := 0
var _releasing := false
var _trail_clock := 0.0
var track_marks := TrackMarks.new()
var _pause: PauseMenu
## Seconds of play since the match started, summed from the physics dt (a pause doesn't count; best times, Blitz).
var _match_time := 0.0
var _win_reason := ""
## Set at the end of a match: a local win goes on to the map selector (the end screen's default), else the menu.
var _can_continue := false
var _wreck_smoke_clock := 0


## Physics interpolation off for the match as a whole (views, cameras, effects move every frame), on only for what
## moves in the physics tick: vehicles (`deploy`), rounds, turrets, troops, drones. Set here rather than relying on
## `Main`, so a match built on its own (the tests) draws the same way.
func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Main menu entry point. False when the map can't be loaded (nothing is set up then; go back to the menu).
func start(entry: Dictionary, p_mode: int = Mode.SOLO) -> bool:
	mode = p_mode as Mode
	map_entry = entry
	if entry.has("war"):
		war = WarRuntime.new()
		if not entry["war"] is Dictionary or not war.configure(self, entry["war"]):
			return false
		if mode != Mode.CLIENT:
			local_slot = 0
	# A map from the editor arrives already loaded (`rfm`); the rest are files in `GamePaths`' maps folder.
	rfm = entry["rfm"] if entry.has("rfm") else GamePaths.load_map(str(entry.get("path", "")))
	if rfm == null:
		push_error("Could not load map %s" % entry.get("path", entry.get("id", "")))
		return false
	if not player_teams.is_empty() and (not OnlineMatch.valid_teams(player_teams) or not bool(entry.get("team_mode", false))):
		push_error("Invalid shared-team match configuration.")
		return false
	var f := FileAccess.open("res://data/vehicle-stats.json", FileAccess.READ)
	vehicle_stats = JSON.parse_string(f.get_as_text())["vehicles"]
	world.load_rfm(rfm)
	if team_match():
		while world.bunkers.size() < 4:
			world.bunkers.append([])
			world.flag_buildings.append([])
	if quest_controls:
		# The tabletop's sea stops a few tiles round the islands, which are centred on the table.
		var land := world.land_rect().grow(TABLETOP_SEA_TILES)
		terrain.sea_area = Rect2(Vector2(land.position) * MapWorld.TILE - Vector2.ONE * MapWorld.HALF, Vector2(land.size) * MapWorld.TILE)
		terrain.batched = true
		quest_controls.frame_map(
			AABB(Vector3(-MapWorld.HALF, 0.0, -MapWorld.HALF), Vector3(MapWorld.COLS * MapWorld.TILE, 0.0, MapWorld.ROWS * MapWorld.TILE)),
			AABB(Vector3(terrain.sea_area.position.x, 0.0, terrain.sea_area.position.y), Vector3(terrain.sea_area.size.x, 0.0, terrain.sea_area.size.y)))
	_build_environment()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.build(world)
	terrain.gate_shut.connect(func(at: Vector3) -> void: audio.play("GATECLOSE", at))  # on every peer, as the gates
	_build_sky()
	_add_fx()
	projectiles.name = "Projectiles"
	projectiles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON  # moves in the physics tick
	add_child(projectiles)
	projectiles.setup(world, fx)
	projectiles.friendly_fire = war == null
	if war and mode != Mode.CLIENT:
		projectiles.nearby_vehicles = war.nearby_round
	turrets.name = "Turrets"
	turrets.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON  # moves in the physics tick
	add_child(turrets)
	turrets.setup(world, projectiles)
	turrets.allied = same_team
	turrets.drone_at = hazards.drone_at
	troops.name = "Troops"
	troops.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON  # moves in the physics tick
	add_child(troops)
	troops.setup(world, projectiles)
	troops.allied = same_team
	troops.sfx.connect(_sfx_all)
	turrets.troops_meet = troops.round_meets
	turrets.flag_meets = flag_meets_round
	hazards.name = "Hazards"
	hazards.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON  # moves in the physics tick
	add_child(hazards)
	hazards.setup(world, projectiles, fx, turrets, rfm.drones)
	hazards.sfx.connect(_sfx_all)
	audio.name = "Audio"
	add_child(audio)
	add_child(_ui)
	track_marks.name = "TrackMarks"
	add_child(track_marks)
	world.cell_changed.connect(_on_cell_changed)
	projectiles.sfx.connect(_sfx_all)
	ceasefire_left = ceasefire_sec if mode != Mode.SOLO else 0.0
	projectiles.truce = in_ceasefire()
	turrets.truce = in_ceasefire()
	if mode == Mode.CLIENT:
		projectiles.remote = true
		turrets.remote = true
		troops.remote = true
		hazards.remote = true

	var n_seats := 1 if mode == Mode.SOLO else 2
	if mode in [Mode.HOST, Mode.CLIENT]:
		n_seats = world.bunkers.size()
	if war:
		war.setup()
		n_seats = 0
	for i in n_seats:
		var seat := Seat.new()
		seat.slot = i
		seat.team = i
		seat.name = str(names[i]) if i < names.size() else "Player %d" % (i + 1)
		seat.lives = {"jeep": rfm.jeep_lives, "helicopter": rfm.helicopter_lives, "tank": rfm.tank_lives, "asv": rfm.asv_lives}
		if team_match() and flag_team(i) != i:
			seat.lives = seats[flag_team(i)].lives
		seat.start_lives = seat.lives.duplicate()
		seat.sel = KINDS.find("tank")  # the remake's default bay
		var bunkers: Array = world.bunkers[flag_team(seat.team)]
		seat.has_pad = not bunkers.is_empty()
		if seat.has_pad:
			var pad_index := 1 if team_match() and flag_team(i) != i and bunkers.size() > 1 else 0
			var b: Vector2i = bunkers[pad_index]
			seat.pad = world.cell_center(b.x, b.y)
		seat.local = mode == Mode.SOLO or mode == Mode.HOTSEAT or (mode in [Mode.HOST, Mode.VS_CPU] and i == 0) or (mode == Mode.CLIENT and i == local_slot)
		seat.bindings = Bindings.for_slot(0 if mode != Mode.HOTSEAT else i, mode != Mode.HOTSEAT)
		seat.gamepad = i if mode == Mode.HOTSEAT else 0  # solo/online: controller 1; hotseat: one controller each
		seats.append(seat)

	for team in (0 if war else world.flag_buildings.size()):
		var flag := {"building": Vector2i(-1, -1), "state": "none", "pos": Vector2.ZERO, "carrier": -1, "node": _make_flag(team), "frame": 0.0, "relocations": 0, "seen": {}, "water_sec": 0.0, "last_dry": Vector2.INF}
		var candidates: Array = world.flag_buildings[team]
		# Decoys (`updateFlagDecoys`): the flag may move to another house up to ⌊houses / 2⌋ times.
		flag["relocations"] = floori(candidates.size() / 2.0)
		if not candidates.is_empty():
			flag["building"] = candidates[randi() % candidates.size()]
			var b: Vector2i = flag["building"]
			flag["pos"] = world.cell_center(b.x, b.y)
			flag["state"] = "hidden"
		(flag["node"] as Node3D).visible = false
		add_child(flag["node"])
		flags.append(flag)

	_build_views()
	if war:
		for seat in seats:
			if seat.view:
				war.add_picker(seat)
	_build_quest_ceasefire()
	if quest_controls and mode in [Mode.SOLO, Mode.HOTSEAT, Mode.VS_CPU, Mode.HOST, Mode.CLIENT] and TABLETOP_FOG and fog_of_war:
		_add_fog()
	set_daylight(Daylight.wanted())
	_build_snow()
	if mode == Mode.VS_CPU and war == null:
		seats[1].ai = AiPlayer.new(self, seats[1], ai_difficulty)
		seats[1].ai.prepare()
	_prepare_models()
	_match_time = 0.0
	Achievements.begin_match()  # the end screen shows what unlocks from here on
	if mode != Mode.CLIENT:
		# Header byte: mine count; 255 means "default": 4 × level in single-player above level 5, else none.
		var count := rfm.mines
		if count == 255:
			count = 4 * int(entry.get("level", 1)) if mode == Mode.SOLO and int(entry.get("level", 1)) > 5 else 0
		projectiles.place_field_mines(count, hash(str(entry["id"])))
	projectiles.structure_destroyed.connect(func(team: int, cell: Vector2i) -> void:
		for seat in seats:
			if seat.team == team:
				seat.structures += 1
		if _counts_for_achievements(team):
			var owner_team := world.cell_owner(cell.x, cell.y)
			if owner_team >= 0 and owner_team != team:
				Achievements.add_stat("structures")
				if world.tile_info(cell.x, cell.y).get("item") == "turret":
					Achievements.add_stat("turrets"))
	troops.run_over.connect(func(at: Vector3) -> void: fx.blood(at, 0.6))  # as for a crushed tent, one man's worth
	troops.crushed.connect(func(team: int) -> void:
		if _counts_for_achievements(team):
			Achievements.add_stat("crushed"))
	projectiles.mine_kill.connect(func(team: int) -> void:
		if _counts_for_achievements(team):
			Achievements.add_stat("mine_kills"))
	for seat in seats:
		_enter_pool(seat, "Choose a spawn, then a vehicle." if war else "Find the enemy flag. Bring it home in the jeep.")
	# Fade in from black.
	var fade := ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(fade)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 0.0, 0.7).set_ease(Tween.EASE_IN)
	tw.tween_callback(fade.queue_free)
	return true


## What a first deploy, hit or mine would otherwise make in the middle of play: each side's vehicle models, the materials
## they show, and the Original graphics' shaders if they were picked after the title built the rest (`ShaderWarmup`).
func _prepare_models() -> void:
	var prepared := {}
	for seat in seats:
		if prepared.has(seat.team):
			continue
		prepared[seat.team] = true
		for kind in KINDS:
			if OriginalArt.in_use():
				Models.vehicle(kind, seat.team).free()
			else:
				Models.vehicle_scene(kind, seat.team)
	Vehicle.prepare_materials()
	Projectiles.prepare_materials()
	if OriginalArt.in_use() and not ShaderWarmup.original_done and DisplayServer.get_name() != "headless":
		var warmup := ShaderWarmup.new()
		warmup.process_mode = Node.PROCESS_MODE_ALWAYS  # behind the pause menu too
		add_child(warmup)


# ── the look ──────────────────────────────────────────────────────────────────


## Draws the match again in the look that is in use now (`OriginalArt.use`, `Scenery.use`), just as it stands: the
## player's own (Configure → Screen), so it can change while the match is paused, or online while it goes on. Everything
## that draws makes its nodes anew from what it is; nothing the match goes by changes. What only shows and would pass
## anyway (explosions, smoke, flying debris, splats, tracks) is gone.
func relook() -> void:
	var at := fx.get_index()
	fx.free()
	fx = Fx.new()
	_add_fx()
	move_child(fx, at)
	_light()
	_build_sky()
	_build_snow()
	terrain.relook()
	projectiles.relook(fx)
	turrets.relook()
	troops.relook()
	hazards.relook(fx)
	for c in get_children():
		if c is Vehicle and not c.is_queued_for_deletion():
			(c as Vehicle).relook()
	for team in flags.size():
		_remake_flag(team)
	_place_flag_nodes()
	track_marks.relook()
	for seat in seats:
		if seat.view:
			seat.view.pool.relook()
	if daylight:
		_hour = daylight.clock
	set_daylight(Daylight.wanted())  # none in the Original graphics
	if daylight:
		if Daylight.held < 0.0:
			daylight.clock = _hour
		daylight.relight()
	_prepare_models()


func _add_fx() -> void:
	fx.name = "Fx"
	add_child(fx)
	# Debris landings (`sub_428A30`) run on every peer, so their sounds play locally.
	fx.surface_at = func(at: Vector3) -> String:
		if world.water_level(at.x, -at.z) > 0:
			return "water"
		return "concrete" if world.surface(at.x, -at.z) in ["road", "bridge"] else "ground"
	fx.sfx.connect(func(n: String, at: Vector3) -> void: audio.play(n, at))
	if mode == Mode.HOST:
		fx.played.connect(func(kind: String, at: Vector3, s: float) -> void: _to_client("net_fx", [kind, at, s]))


## Clouds and gulls over the map; the original has none, and they would hide the tabletop.
func _build_sky() -> void:
	if quest_controls:
		return
	var there := get_node_or_null("Sky")
	if there and OriginalArt.in_use():
		there.free()
	elif there == null and not OriginalArt.in_use():
		var sky := SkyLife.new()
		sky.name = "Sky"
		add_child(sky)
		sky.build(world)


## Snow in front of each camera, in a scenery where it falls.
func _build_snow() -> void:
	for snow in _snow:
		snow.free()
	_snow.clear()
	if Scenery.number("snowfall") <= 0.0 or quest_controls:  # the flakes fall in room space
		return
	var watching: Array = seats.filter(func(s: Seat) -> bool: return s.view != null)
	for i in watching.size():
		_snow.append(Snowfall.over(watching[i].view.camera, i, watching.size()))
		add_child(_snow[i])


func _build_views() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 4)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = quest_controls == null
	_ui.add_child(bg)
	_ui.add_child(row)
	var solo_view := mode != Mode.HOTSEAT
	for seat in seats:
		if not seat.local:
			continue
		var view := PlayerView.new()
		view.name = "View%d" % (seat.slot + 1)
		if team_match():
			view.death.enemy_team = flag_team(player_teams.find(1 - player_teams[seat.team]))
		row.add_child(view)
		view.setup(seat.slot, seat.team, world, vehicle_stats, rfm.map_name, seat.bindings, solo_view, quest_controls != null)
		view.camera.pane = -1 if solo_view else view.get_index()
		view.camera.match_style = camera_style
		var spawn := seat.pad if seat.has_pad else Vector2.ZERO
		view.camera.snap_to(MapWorld.to_3d(spawn.x, spawn.y))
		seat.view = view
		view.set_player_name("%s · %s" % [seat.name, team_title(seat.team)] if team_match() else seat.name)
		view.show_name_tag(mode != Mode.SOLO)


func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	if quest_controls and quest_controls.passthrough_enabled:
		e.background_color = Color(0.0, 0.0, 0.0, 0.0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ssao_radius = 1.5
	e.ssao_intensity = 1.2
	env.environment = e
	env.add_to_group(Display.CORNER_GROUP)
	_environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	_sun = sun
	_light()
	Display.soften(sun)
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)


## The scenery's own light. The Original graphics show their colours as they are: no film look, no darkened corners, and
## no shadows but the original's own pictures of them, so the sun needn't work any out.
func _light() -> void:
	_environment.background_color = Color(0.0, 0.0, 0.0, 0.0) if quest_controls and quest_controls.passthrough_enabled else Scenery.color("sky")
	_environment.ambient_light_color = Scenery.color("ambient")
	_environment.ambient_light_energy = Scenery.number("ambient_energy")
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR if OriginalArt.in_use() else Environment.TONE_MAPPER_FILMIC
	# The headset draws both eyes at once, through a mobile chip: no shadow or corner-shade passes there.
	_environment.ssao_enabled = Display.corner_shade() and quest_controls == null
	_sun.shadow_enabled = not OriginalArt.in_use() and quest_controls == null
	_sun.rotation = Vector3(deg_to_rad(Scenery.number("sun_pitch")), deg_to_rad(Daylight.NOON_YAW), 0)
	_sun.light_energy = Scenery.number("sun_energy")
	_sun.light_color = Scenery.color("sun")


## Turns the day-night cycle (`Daylight`) on or off for this match: on, from the morning; off, back in the
## scenery's own light at once. The player's own (Configure → Screen), so it can change while the match is paused.
func set_daylight(on: bool) -> void:
	on = on and not OriginalArt.in_use() and quest_controls == null  # the original's day never ends; no night sky in the room
	if on == (daylight != null):
		return
	if not on:
		daylight.stop()
		daylight = null
		return
	daylight = Daylight.new()
	daylight.name = "Daylight"
	daylight.sun = _sun
	daylight.environment = _environment
	daylight.terrain = terrain
	for seat in seats:
		if seat.view:
			daylight.pools.append(seat.view.pool)
	add_child(daylight)

# Quest only: the map starts under fog so the flag has to be searched for.
func _add_fog() -> void:
	var fog := FogOfWar.new()
	fog.name = "FogOfWar"
	fog.private_online = mode in [Mode.VS_CPU, Mode.HOST, Mode.CLIENT]
	add_child(fog)
	fog.setup(world.land_rect().grow(TABLETOP_SEA_TILES).intersection(Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS)))
	for seat in seats:
		if seat.local:
			if seat.has_pad:
				fog.reveal(seat.pad, FogOfWar.HOME_RADIUS)
			fog.reveal_owned(world, flag_team(seat.team))
	_fog = fog


# ── motor pool ────────────────────────────────────────────────────────────────


func _enter_pool(seat: Seat, msg: String) -> void:
	if (team_match() or war != null) and seat.fleet_reserved:
		if seat.vehicle and not seat.vehicle.is_destroyed():
			seat.lives[seat.vehicle.kind] += 1
		seat.fleet_reserved = false
	seat.state = State.POOL
	seat.pool_light = 0
	if seat.vehicle:
		seat.vehicle.queue_free()
		seat.vehicle = null
	seat.pool_msg = msg
	if seat.lives.get(KINDS[seat.sel], 0) <= 0:
		_cycle(seat, 1)
	if mode != Mode.CLIENT and _no_lives_left(seat):
		if war:
			war.check_win()
		elif team_match():
			_check_team_loss(seat)
		elif seats.size() <= 2:
			_win_reason = "vehicles"
			_win(1 - seat.team)
		else:
			_eliminate(seat, "Out of vehicles: you are out of the match.")
		if (not team_match() and war == null) or result >= 0:
			return
	if seat.view:
		seat.view.show_pool(seat.lives, seat.sel, msg)
	_update_music()


## Three or four sides: `seat` takes no further part, its flag staying there to be taken. The last side in wins.
func _eliminate(seat: Seat, msg: String) -> void:
	if seat.out:
		return
	seat.out = true
	seat.state = State.POOL
	seat.pool_msg = msg
	if seat.view:
		seat.view.show_pool(seat.lives, seat.sel, msg)
	var left := seats.filter(func(s: Seat) -> bool: return not s.out)
	if left.size() == 1 and not team_match():
		_win_reason = "vehicles"
		_win(left[0].team)
	elif team_match():
		_check_team_loss(seat)
	_update_music()


## A waiting player can deploy again if their teammate returns a vehicle.
func _check_team_loss(seat: Seat) -> void:
	var members := seats.filter(func(s: Seat) -> bool: return same_team(s.team, seat.team))
	var connected := members.filter(func(s: Seat) -> bool: return not s.out)
	var reserved := connected.any(func(s: Seat) -> bool: return s.fleet_reserved)
	if connected.is_empty() or (_no_lives_left(seat) and not reserved):
		var enemy := seats.filter(func(s: Seat) -> bool: return not same_team(s.team, seat.team))
		if not enemy.is_empty():
			_win_reason = "vehicles"
			_win(enemy[0].team)


## Online host, three or four players: a guest left; its side is out and the match goes on.
func drop_player(slot: int) -> void:
	if result >= 0 or slot < 0 or slot >= seats.size():
		return
	var seat := seats[slot]
	if war:
		war.rules.roster[slot]["bot"] = true
		seat.suspended = false
		seat.ai = WarAi.new(self, seat)
		return
	_release_flag(seat)
	if seat.vehicle:
		seat.vehicle.queue_free()
		seat.vehicle = null
	seat.input_queue.clear()
	seat.input = {}
	if team_match():
		seat.fleet_reserved = false
	else:
		for kind in seat.lives:
			seat.lives[kind] = 0
	_eliminate(seat, "%s left the match." % seat.name)


func suspend_player(slot: int, suspended := true) -> void:
	if slot < 0 or slot >= seats.size():
		return
	var seat := seats[slot]
	seat.suspended = suspended
	seat.input_queue.clear()
	seat.input = {}
	seat.input_ack = 0
	seat.input_silence = SILENCE_TICKS + 1


func _no_lives_left(seat: Seat) -> bool:
	for k in KINDS:
		if seat.lives[k] > 0:
			return false
	return true


## Bay grid (`motorPoolUi.ts`): helicopter | tank on top, ASV | jeep below. Moving onto an empty bay skips
## clockwise (jeep → ASV → helicopter → tank) to the first kind still in stock; off the grid does nothing.
const BAY_GRID := {"helicopter": Vector2i(0, 0), "tank": Vector2i(1, 0), "asv": Vector2i(0, 1), "jeep": Vector2i(1, 1)}
const BAY_CLOCKWISE := ["jeep", "asv", "helicopter", "tank"]


func _move_bay(seat: Seat, dir: String) -> void:
	var at: Vector2i = BAY_GRID[KINDS[seat.sel]]
	var step: Vector2i = {"up": Vector2i(0, -1), "down": Vector2i(0, 1), "left": Vector2i(-1, 0), "right": Vector2i(1, 0)}[dir]
	var to := at + step
	if to.x < 0 or to.y < 0 or to.x > 1 or to.y > 1:
		return
	var kind: String = BAY_GRID.find_key(to)
	var first := BAY_CLOCKWISE.find(kind)
	for i in 4:
		var k: String = BAY_CLOCKWISE[(first + i) % 4]
		if seat.lives.get(k, 0) > 0:
			if KINDS.find(k) != seat.sel:
				seat.sel = KINDS.find(k)
				_sfx_seat(seat, "CLICK")
			return


func _cycle(seat: Seat, step: int) -> void:
	for i in 4:
		seat.sel = (seat.sel + step + 4) % 4
		if seat.lives.get(KINDS[seat.sel], 0) > 0:
			return


## Motor pool input: "left", "right", "deploy" or "pick" (with a bay index).
func pool_action(seat: Seat, action: String, arg: int = 0) -> void:
	if seat.state != State.POOL or seat.out or result >= 0:
		return
	if mode == Mode.CLIENT:
		rpc_id(1, "net_pool", action, arg, online_round)
		return
	if action == "spawn" and war:
		war.select(seat, arg)
		return
	if action == "pick" and (arg < 0 or arg >= KINDS.size()):
		return
	match action:
		"up", "down", "left", "right":
			_move_bay(seat, action)
		# Until the pool is lit it takes no pick (`sub_40BC40`); moving between bays it takes at once.
		"pick":
			seat.sel = arg
			if seat.pool_light >= MotorPool.LIT:
				_begin_launch(seat, KINDS[arg])
		"deploy":
			if seat.pool_light >= MotorPool.LIT:
				_begin_launch(seat, KINDS[seat.sel])
	if seat.view and seat.state == State.POOL:
		seat.view.show_pool(seat.lives, seat.sel, seat.pool_msg)


## The chosen vehicle drives onto the bunker lift and rides up; it appears on the pad once the pool has faded out
## (`MotorPool.launch_plan`).
func _begin_launch(seat: Seat, kind: String) -> void:
	if _shared_pad_busy(seat):
		seat.pool_msg = "Your deployment pad is occupied. Wait until it is clear."
		_sfx_seat(seat, "OUTAMMO")
		return
	if seat.lives.get(kind, 0) <= 0 or not seat.has_pad:
		_sfx_seat(seat, "OUTAMMO")
		return
	if war:
		if not war.reserve(seat, kind):
			_sfx_seat(seat, "OUTAMMO")
			return
	elif team_match():
		seat.lives[kind] -= 1
		seat.fleet_reserved = true
	seat.state = State.LAUNCHING
	seat.launch_kind = kind
	seat.launch_tick = 0
	if seat.view:
		seat.view.pool.play_launch(kind)


func deploy(seat: Seat, kind: String) -> void:
	if _shared_pad_busy(seat):
		seat.pool_msg = "Your deployment pad is occupied. Wait until it is clear."
		if (team_match() or war != null) and seat.fleet_reserved:
			seat.lives[seat.launch_kind] += 1
			seat.fleet_reserved = false
			if war:
				war.rules.release(seat.slot)
		seat.state = State.POOL
		seat.pool_light = 0
		if seat.view:
			seat.view.pool.set_active(false)
			seat.view.show_pool(seat.lives, seat.sel, seat.pool_msg)
		return
	if (not seat.fleet_reserved and seat.lives.get(kind, 0) <= 0) or not seat.has_pad:
		_sfx_seat(seat, "OUTAMMO")
		seat.state = State.POOL
		return
	if war and not seat.fleet_reserved:
		if not war.reserve(seat, kind):
			seat.state = State.POOL
			return
	elif team_match() and not seat.fleet_reserved:
		seat.lives[kind] -= 1
		seat.fleet_reserved = true
	seat.launch_kind = kind
	seat.deploys += 1
	seat.kinds_used[kind] = true
	var v := _spawn_vehicle(seat, kind)
	v.deploy_id = seat.deploys
	v.launch_from_bunker()
	seat.vehicle = v
	seat.pad_armed = false
	seat.state = State.DRIVING
	seat.input_queue.clear()
	seat.input_spare = INPUT_BACKLOG
	seat.input_spare_ticks = 0
	if seat.view:
		seat.view.hide_pool()
		seat.view.camera.target = v
	if not is_inside_tree():
		return
	if not OriginalArt.in_use():
		_after(Vehicle.RISE_TIME * 0.7, func() -> void:
			for i in 6:
				var a := TAU * i / 6.0
				fx.puff(MapWorld.to_3d(seat.pad.x + cos(a) * 1.8, seat.pad.y + sin(a) * 1.8, 0.2), 0.6, Scenery.dust(Color(0.85, 0.75, 0.58, 0.6)), 1.0))
	_update_music()


func _shared_pad_busy(seat: Seat) -> bool:
	if war:
		var point: int = war.picks[seat.slot]
		return point >= 0 and not war.clear_at(seat, point)
	if not team_match():
		return false
	for other in seats:
		if other == seat or not same_team(other.team, seat.team):
			continue
		if other.pad == seat.pad and other.state in [State.LAUNCHING, State.LOWERING]:
			return true
		if other.vehicle and not other.vehicle.drowned:
			var clearance := PAD_ARM_DIST if other.pad == seat.pad else other.vehicle.radius + 1.2
			if Vector2(other.vehicle.x, other.vehicle.z).distance_to(seat.pad) < clearance:
				return true
	return false


func _spawn_vehicle(seat: Seat, kind: String) -> Vehicle:
	var v := Vehicle.new()
	v.name = "P%d_%s_%d" % [seat.slot + 1, kind, seat.deploys]
	v.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON  # drawn between physics ticks (`Main`)
	add_child(v)
	v.setup(kind, seat.team, world, vehicle_stats[kind], seat.pad)
	if war and mode != Mode.CLIENT:
		v.nearby_bodies = war.nearby_body
		war.track(v, seat.slot)
	v.remote = mode == Mode.CLIENT
	if seat.view:
		v.hit.connect(func(amount: float) -> void:
			if seat.view and seat.vehicle == v:
				seat.view.camera.shake(clampf(amount / 60.0, 0.25, 1.0)))
	if mode != Mode.CLIENT:
		v.fired.connect(_on_fired)
		v.destroyed.connect(_on_destroyed.bind(seat))
		v.crashed.connect(func(w: Vehicle) -> void:
			# The falling wreck hits the ground: a second explosion (`Game.ts` wreck landing).
			fx.break_up(MapWorld.to_3d(w.x, w.z, 0.2), "helicopter", w.team, w.heading)
			_sfx_all("EXPLLAR", MapWorld.to_3d(w.x, w.z, 0.2))
			_shake_near(Vector2(w.x, w.z), 0.9))
		# Its own sounds (reload, servo, tyres, out of ammo…) are where it is, for every ear near (`Audio.play`).
		v.sfx.connect(func(n: String, at: Vector3) -> void: _sfx_all(n, at))
	return v


# ── input ─────────────────────────────────────────────────────────────────────


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_START:
			if result < 0:
				_open_pause()
			else:
				_leave_match()
			return
		if result >= 0 and jb.button_index == JOY_BUTTON_A:
			_leave_match()
			return
		for seat in seats:
			if seat.local and seat.state == State.POOL and seat.gamepad == jb.device:
				var action := Bindings.pad_pool_action(jb)
				if action == "map":
					if seat.view and seat.view.pool.is_lit():
						seat.view.pool.toggle_map()
				elif action != "":
					pool_action(seat, action)
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := event as InputEventKey
	if key.physical_keycode == KEY_ESCAPE:
		if result < 0:
			_open_pause()
		else:
			exit_to_menu.emit()
		return
	if key.physical_keycode == KEY_M:
		audio.toggle_music()
		return
	if result >= 0:
		if key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_leave_match()
		return
	for seat in seats:
		if not seat.local or seat.state != State.POOL:
			continue
		# As the remake: drive keys move round the 2×2 bays, primary deploys, secondary shows the map.
		var b := seat.bindings
		if Bindings.matches(b, "forward", key):
			pool_action(seat, "up")
		elif Bindings.matches(b, "back", key):
			pool_action(seat, "down")
		elif Bindings.matches(b, "left", key):
			pool_action(seat, "left")
		elif Bindings.matches(b, "right", key):
			pool_action(seat, "right")
		elif Bindings.matches(b, "primary", key):
			pool_action(seat, "deploy")
		elif Bindings.matches(b, "secondary", key):
			if seat.view and seat.view.pool.is_lit():  # only once the pool is lit, as a pick (`pool_action`)
				seat.view.pool.toggle_map()
		elif mode != Mode.HOTSEAT and key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_4:
			pool_action(seat, "pick", key.physical_keycode - KEY_1)


func _seat_input(seat: Seat) -> Dictionary:
	if seat.local and online_suspended:
		return {}
	if autoplay and seat.slot == 0:
		return _autopilot(seat)
	if seat.ai:
		return seat.ai.drive(get_physics_process_delta_time())
	if seat.local:
		if quest_controls:
			return quest_controls.read_vehicle_input(seat.vehicle)
		if input_source.is_valid():
			return input_source.call(seat)
		return Bindings.read_with_pad(seat.bindings, seat.vehicle.kind == "helicopter", seat.gamepad)
	if mode == Mode.HOST:
		return _guest_input(seat)
	return seat.input  # (the tests drive a seat this way)


## Host: the guest's input for this tick. Its inputs are taken one a tick, in the order sent, so its vehicle here does
## what its own copy did there (`_predict_own`); with none waiting, the last one again.
##
## Inputs come in bunches: a line that jitters, or a host drawing fewer frames than ticks, which then gets two or
## three at once and plays them over the ticks of that frame. So some may wait. But inputs that were waiting after
## every tick of a whole second (INPUT_SPARE_TICKS) are not a bunch being worked off, they are the vehicle running
## that far behind its player's hands (they came all at once after a stall on the other side): the oldest of those go
## unplayed.
func _guest_input(seat: Seat) -> Dictionary:
	if seat.suspended:
		return {}
	while seat.input_queue.size() > INPUT_BACKLOG:
		seat.input_queue.pop_front()
	if not seat.input_queue.is_empty():
		var next: Array = seat.input_queue.pop_front()
		seat.input_ack = next[0]
		seat.input = next[1]
		seat.input_silence = 0
	else:
		seat.input_silence += 1
		if seat.input_silence > SILENCE_TICKS:
			seat.input = {}
	seat.input_spare = mini(seat.input_spare, seat.input_queue.size())
	seat.input_spare_ticks += 1
	if seat.input_spare_ticks >= INPUT_SPARE_TICKS:
		for i in seat.input_spare:
			seat.input_queue.pop_front()
		seat.input_spare = INPUT_BACKLOG
		seat.input_spare_ticks = 0
	return seat.input


## Smoke-test driver (`--autoplay`): head for the enemy flag building and keep firing.
func _autopilot(seat: Seat) -> Dictionary:
	# Back up and swing round when pressed against something.
	var dt := get_physics_process_delta_time()
	if seat.unstick > 0.0:
		seat.unstick -= dt
		return {"throttle": -1.0, "steer": 1.0, "turret": 0.0, "strafe": 0.0}
	seat.stuck = seat.stuck + dt if seat.vehicle.horizontal_speed < 0.3 and seat.pad_armed else 0.0
	if seat.stuck > 0.6:
		seat.stuck = 0.0
		seat.unstick = 0.9
	if Vector2(seat.vehicle.x, seat.vehicle.z).distance_to(seat.pad) > PAD_ARM_DIST:
		seat.pad_armed = true  # the online client does not run `_check_bunker`, so track it here too
	if autoplay_mode == "home" or seat.vehicle.carrying_flag:
		var target := seat.pad + (Vector2(0, -12) if not seat.pad_armed else Vector2.ZERO)
		var to_home := target - Vector2(seat.vehicle.x, seat.vehicle.z)
		var err_home := angle_difference(seat.vehicle.heading, atan2(to_home.x, to_home.y))
		var near := seat.pad_armed and to_home.length() < 6.0
		var v := seat.vehicle
		if near:
			# Brake with reverse; steering alone would drive the jeep forward.
			var throttle := -1.0 if v.drive_speed > 3.0 else (1.0 if absf(err_home) < 0.4 else 0.0)
			var on_pad := to_home.length() < 1.5 and v.horizontal_speed < 4.0
			return {"throttle": throttle, "steer": clampf(err_home * 2.0, -1.0, 1.0) if v.drive_speed > 0.5 else 0.0, "turret": 0.0, "strafe": 0.0, "primary": on_pad and Engine.get_physics_frames() % 2 == 0}
		return {"throttle": 1.0, "steer": clampf(err_home * 2.0, -1.0, 1.0), "turret": 0.0, "strafe": 0.0}
	var flag: Dictionary = _enemy_flag(seat)
	var to: Vector2 = flag["pos"] - Vector2(seat.vehicle.x, seat.vehicle.z)
	var err := angle_difference(seat.vehicle.heading, atan2(to.x, to.y))
	# Not on its own pad, where a fire button takes it back down (`_pad_request`).
	var fire := Engine.get_physics_frames() % 40 == 0 and not _can_go_down(seat)
	return {"throttle": 1.0, "steer": clampf(err * 2.0, -1.0, 1.0), "turret": 0.0, "strafe": 0.0, "primary": fire}


# ── simulation ────────────────────────────────────────────────────────────────


func _physics_process(dt: float) -> void:
	if war and mode == Mode.HOST and not net_ready:
		return
	_frame += 1
	world.tick()  # the guest too: it runs the wall records of the stage changes the host sends (`MapWorld.tick`)
	_release_late()
	if result < 0:
		_match_time += dt
	if mode == Mode.CLIENT:
		_client_frame(dt)
		return
	_age_wrecks(dt)
	_tick_ceasefire(dt)
	if war:
		war.tick()
	var all: Array = []
	for seat in seats:
		if seat.vehicle and not seat.vehicle.drowned:
			all.append(seat.vehicle)
	all.append_array(wrecks)
	if war:
		war.rebuild_space(all)
	for seat in seats:
		if seat.state == State.POOL:
			seat.pool_light = mini(seat.pool_light + MotorPool.LIGHT_STEP, MotorPool.LIT)
		if seat.ai and seat.state == State.POOL and result < 0:
			var pick := seat.ai.pool_pick(dt)
			if pick >= 0:
				pool_action(seat, "pick", pick)
			continue
		if seat.state == State.LAUNCHING:
			# The bay's lift script, a step a tick from the one after the pick (`sub_40C1B0`): its sounds (the upper
			# row's PreRaise at full rate as the empty lift climbs, PreRaise as the vehicle rolls on, Raise as the lift
			# starts up), and the hand-over to the match once the pool has faded out.
			seat.launch_tick += 1
			var plan := MotorPool.launch_plan(seat.launch_kind)
			if plan["sounds"].has(seat.launch_tick):
				_sfx_seat(seat, plan["sounds"][seat.launch_tick])
			if seat.launch_tick >= int(plan["ticks"]):
				deploy(seat, seat.launch_kind)
			continue
		var v := seat.vehicle
		if v == null:
			continue
		v.others = all
		if seat.state == State.DRIVING:
			var inp := _seat_input(seat) if result < 0 else {}
			if result < 0 and _pad_request(seat, inp):
				continue
			v.tick(dt, inp)
			if seat.state == State.DRIVING and result < 0:
				_check_bunker(seat, dt)
				if seat.state == State.DRIVING:  # still out (not just returned to the bunker)
					_check_depots(seat, dt)
		elif seat.state == State.DEAD:
			v.tick(dt, {})
			_tick_death(seat, dt)
		elif seat.state == State.LOWERING:
			v.tick(dt, {})
			seat.lower_tick += 1
			if seat.lower_tick == LOWER_FADE_TICK and seat.view:
				seat.view.fade_out()
			if seat.lower_tick >= LOWER_POOL_TICK:
				_enter_pool(seat, "Back in the bunker.")
		if war and is_instance_valid(v):
			war.track(v)
	_update_flags()
	var alive: Array = []
	for seat in seats:
		if seat.vehicle and not seat.vehicle.is_destroyed():
			alive.append(seat.vehicle)
	projectiles.vehicles = alive
	turrets.vehicles = alive
	var wrecked: Array = wrecks.duplicate()
	for seat in seats:
		if seat.vehicle and seat.vehicle.is_destroyed() and not seat.vehicle.drowned:
			wrecked.append(seat.vehicle)
	projectiles.wrecks = wrecked
	turrets.wrecks = wrecked
	troops.vehicles = alive
	troops.wrecks = wrecked
	hazards.vehicles = alive
	_update_views()
	if mode == Mode.HOST and net_ready and _frame % SNAPSHOT_EVERY == 0:
		_send_snapshot()
	if mode == Mode.HOST and net_ready and FollowCamera.style_wanted() != _camera_sent:
		_camera_sent = FollowCamera.style_wanted()
		_to_client("net_camera", [_camera_sent])


## Original/web: driving the flag-carrying jeep fully onto your own bunker pad wins straight away (no key), when
## its whole round outline (radius) is inside the pad's one-tile half-width.
const BUNKER_ACTIVATION_HALF := MapWorld.TILE


func _send_snapshot() -> void:
	var raw := var_to_bytes(_snapshot())
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	if war == null or packed.size() <= WAR_SNAPSHOT_CHUNK:
		_to_client("net_snapshot", [packed, raw.size()])
		return
	# Keep each War datagram below ENet's MTU; incomplete frames never replace a whole snapshot.
	var count := ceili(float(packed.size()) / WAR_SNAPSHOT_CHUNK)
	for i in count:
		var part := {"f": _frame, "n": count, "i": i, "r": raw.size(),
			"p": packed.slice(i * WAR_SNAPSHOT_CHUNK, (i + 1) * WAR_SNAPSHOT_CHUNK)}
		_to_client("net_snapshot", [var_to_bytes(part), 0])


func _check_bunker(seat: Seat, _dt: float) -> void:
	var v := seat.vehicle
	if war and war.check_home(seat):
		return
	if war == null and v.kind == "jeep" and v.carrying_flag:
		if absf(v.x - seat.pad.x) + v.radius <= BUNKER_ACTIVATION_HALF and absf(v.z - seat.pad.y) + v.radius <= BUNKER_ACTIVATION_HALF:
			_sfx_seat(seat, "DING")
			_win(seat.team)
			return
	var d := Vector2(v.x, v.z).distance_to(seat.pad)
	if d > PAD_ARM_DIST:
		seat.pad_armed = true  # only the computer player's plans use this now
	if v.kind == "helicopter" and v.is_landing():
		if v.landed:
			_return_to_pool(seat)


## On your bunker pad, any fire button takes you down (the helicopter lands first) instead of firing. As in the web
## remake, that works whenever you are on the pad, also straight after coming up (once the lift is up): no need to
## drive off first.
func _pad_request(seat: Seat, input: Dictionary) -> bool:
	var pressed: bool = input.get("primary", false) or input.get("secondary", false) or input.get("tertiary", false)
	var edge := pressed and not seat.fire_held
	seat.fire_held = pressed
	if not edge or not _can_go_down(seat):
		return false
	if seat.vehicle.kind == "helicopter":
		seat.vehicle.begin_landing(seat.pad)
	else:
		_return_to_pool(seat)
	return true


## Whether a fire button would take this seat's vehicle down into its bunker now (the pad lights up while it does).
func _can_go_down(seat: Seat) -> bool:
	var v := seat.vehicle
	if _shared_pad_busy(seat):
		return false
	if not seat.has_pad or v == null or v.is_destroyed() or v.is_landing() or seat.state != State.DRIVING:
		return false
	if v.rising > 0.0 or v.leaving > 0:
		# Not until the lift is up: the original has no vehicle before then (`sub_437B80` → `sub_419C30`). Nor before it
		# answers its controls: its first state runs instead of the pad's test (`sub_41A3F0`), or drives it off the pad.
		return false
	var d := Vector2(v.x, v.z).distance_to(seat.pad)
	if v.kind == "helicopter":
		return d < 3.0 and v.altitude >= Vehicle.HELI_CRUISE_ALTITUDE
	return d < PAD_ENTER_DIST and v.horizontal_speed < 4.0


## Down the lift (`sub_438040`): the original starts the Raise record and stops it in the same call, so it is silent.
func _return_to_pool(seat: Seat) -> void:
	var v := seat.vehicle
	if war == null and v.kind == "jeep" and v.carrying_flag:
		_win(seat.team)
		return
	_release_flag(seat)  # our own flag goes back into a flag house
	# Ride the lift down first: centre on the pad, the vehicle sinks out of sight on the deck as the hatch shuts over
	# it (`_update_hatch`), then the bunker.
	v.x = seat.pad.x
	v.z = seat.pad.y
	v.drive_speed = 0.0
	v.lowering = Vehicle.LOWER_TIME
	v.center_on_lift()
	seat.lower_tick = 0
	seat.state = State.LOWERING


## Original `sub_41AFA0`: a depot's pad hook (`sub_402970`) records the depot on a vehicle that comes onto the pad, of
## either side; only an intact depot has the pad and the hook. Stopped (≤ 0.05 wu/s) and on the ground on the recorded
## depot's pad, the vehicle fills up, whatever has become of the depot since: one destroyed while a vehicle stands
## there filling goes on filling it until it drives off. Stopped anywhere else, the record is dropped.
func _check_depots(seat: Seat, dt: float) -> void:
	var v := seat.vehicle
	var candidates: Array = war.nearby_depots(Vector2(v.x, v.z)) if war else world.depots
	for d in candidates:
		var cell: Vector2i = d["cell"]
		if world.cell_stage(cell.x, cell.y) != MapWorld.Stage.DESTROYED and _on_depot_pad(v, cell):
			v.depot = d
			break
	if v.horizontal_speed > 0.05 or v.is_airborne() or v.depot.is_empty():
		return
	if not _on_depot_pad(v, v.depot["cell"]):
		v.depot = {}
		return
	var kind: String = v.depot["kind"]
	if v.refill(DEPOT_RATE if kind == "fuelDepot" else 0.0, DEPOT_RATE if kind == "ammoDepot" else 0.0, dt):
		# DING every 40 ticks while something is actually flowing in.
		seat.refill_clock -= dt
		if seat.refill_clock <= 0.0:
			seat.refill_clock = 40.0 / 60.0
			_sfx_all("DING", v.sound_at())  # `sub_41AFA0`: on the vehicle


## Whether a vehicle has pulled onto a depot's pad: its centre within the pad's width, from the pad's inner edge
## out to a vehicle length beyond the tile (the nose on the stripes is enough).
func _on_depot_pad(v: Vehicle, cell: Vector2i) -> bool:
	return on_depot_pad(Vector2(v.x, v.z), cell)


## The same for a place; `margin` makes the pad that much larger all round.
func on_depot_pad(p: Vector2, cell: Vector2i, margin: float = 0.0) -> bool:
	var e := world.depot_entry(cell.x, cell.y)
	var d := p - world.cell_center(cell.x, cell.y)
	var along := d.dot(e)
	var across := absf(d.dot(Vector2(-e.y, e.x)))
	return across < 1.9 + margin and along > 2.0 - MapWorld.DEPOT_PAD - 0.1 - margin and along < 2.0 + DEPOT_REACH + margin


func _on_fired(spec: Dictionary) -> void:
	if spec["weapon"] == "grenade":
		spec["target"] = _grenade_target(spec)
	projectiles.spawn(spec)


## Where a jeep's grenade goes (`sub_434C00`), whichever way the jeep faces: an enemy vehicle on the ground within
## 7.65 wu; else what the jeep last touched (`Vehicle.touched_cell`, `touched_vehicle`), while it stands and is no
## further off than that, the nearer of the cell and the vehicle. Any cell that stops a jeep counts, its own side's
## too; of vehicles only the enemy's and their wrecks. With nothing touched in reach, 48 to 62 px ahead (6–7.75 wu),
## −4 to +3 64ths of a turn off its heading.
func _grenade_target(spec: Dictionary) -> Vector2:
	var shooter := spec["shooter"] as Vehicle
	var here := Vector2(shooter.x, shooter.z)
	for seat in seats:
		var e := seat.vehicle
		if e and e != shooter and e.team != shooter.team and not e.is_destroyed() and not e.on_lift() and e.altitude < 0.625:
			if here.distance_to(Vector2(e.x, e.z)) <= GRENADE_RANGE:
				return Vector2(e.x, e.z)
	var best := Vector2.INF
	var best_d := GRENADE_RANGE
	var cell := shooter.touched_cell
	if cell.x >= 0 and world.cell_stage(cell.x, cell.y) != MapWorld.Stage.DESTROYED:
		# Plants and rocks stand off their cell's middle, and that is where it goes (the shape's hook, `sub_402840`).
		var c := world.cell_center(cell.x, cell.y) + world.veg_offset(cell.x, cell.y)
		if here.distance_to(c) <= best_d:
			best_d = here.distance_to(c)
			best = c
	if is_instance_valid(shooter.touched_vehicle):
		var v := shooter.touched_vehicle
		var at := Vector2(v.x, v.z)
		if v.team != shooter.team and v.is_destroyed() == shooter.touched_wreck and here.distance_to(at) <= best_d:
			best = at
	if best != Vector2.INF:
		return best
	var dir: Vector2 = spec["dir"]
	var yaw := (floorf(atan2(dir.x, dir.y) / TAU * 64.0) + randi() % 8 - 4) / 64.0 * TAU
	return here + Vector2(sin(yaw), cos(yaw)) * (48 + randi() % 15) / MapWorld.PX_PER_WORLD


## The original's blast for each vehicle (`off_44DE28`, data/effects.json).
const DEATH_RECORD := {"tank": "deathTank", "helicopter": "deathTank", "jeep": "deathJeep", "asv": "deathAsv"}


func _on_destroyed(v: Vehicle, seat: Seat) -> void:
	if (team_match() or war != null) and seat.fleet_reserved:
		seat.fleet_reserved = false
	else:
		seat.lives[v.kind] = maxi(0, seat.lives[v.kind] - 1)
	seat.lost += 1
	var at := MapWorld.to_3d(v.x, v.z, v.altitude)
	if v.drowned:
		fx.sink(at)
		_sfx_all("BUBBLES", at)  # drowning is silent apart from the bubbles
	else:
		fx.big_explosion(at, DEATH_RECORD[v.kind])
		if v.altitude <= 0.0:
			fx.scorch(at, 2.2)
		_sfx_all("BOOM" if v.kind == "jeep" else "EXPLDEB", at)
		_shake_near(Vector2(v.x, v.z), 1.0)
	_release_flag(seat)
	seat.state = State.DEAD
	seat.dead_elapsed = 0.0
	seat.dead_kind = v.kind
	_update_music()


# ── flags ─────────────────────────────────────────────────────────────────────


## Cell index -> the stage its destruction effect last played for (wall-end and other refreshes re-emit
## `cell_changed` without a new stage).
var _fx_stage := {}


## A building type is destroyed (`sub_4377F0` → type callback or `sub_4375D0`): the record from the building table
## (+44; +40 when run over, `sub_4028C0`) plays its fire, flashes and debris (`Fx.building_destruction`) and its op 3
## sounds at their ticks: Boom for buildings, SmallBoom for shot vegetation, BushCrush for tents and crushes, the
## depots ExplLarge then ExplLow / Boom 40 ticks later. Bridge spans also throw planks (`TerrainView`).
func _play_destruction(col: int, row: int) -> void:
	var i := world.idx(col, row)
	var to := world.cell_stage(col, row)
	var from: int = _fx_stage.get(i, MapWorld.Stage.INTACT)
	if to <= from:
		return
	_fx_stage[i] = to
	var shape := Fx.destroyed_shape(world.tile_info(col, row), world.span[i], from, to)
	if shape == "":
		return
	var c := world.cell_center(col, row)
	var e := fx.building_destruction(MapWorld.to_3d(c.x, c.y, 0.0), shape, world.took_crush(col, row), world.cell_owner(col, row))
	if e.is_empty():
		return
	var rec: Dictionary = e["effect"]
	var here := MapWorld.to_3d(c.x, c.y, 0.0)
	for s in rec["sounds"]:
		var sound := str(s[1])
		if float(s[0]) <= 0.0:
			_sfx_all(sound, here)
		else:
			_after(float(s[0]) / 60.0, func() -> void: _sfx_all(sound, here))
	for f in rec["flashes"]:
		var big: bool = float(f[1]) >= 160.0
		_after(float(f[0]) / 60.0, func() -> void: _shake_near(c, 0.7 if big else 0.45))
		break
	if world.tile_info(col, row).get("item") == "buildingTent":
		fx.blood(MapWorld.to_3d(c.x, c.y, 0.0), 1.25)  # the soldiers inside


func _on_cell_changed(col: int, row: int) -> void:
	if mode == Mode.CLIENT:
		return  # effects and sounds arrive from the host
	if mode == Mode.HOST and net_ready:
		_to_client("net_cell", [col, row, world.cell_stage(col, row), world.crushed(col, row)])
	_play_destruction(col, row)
	if war:
		war.cell_changed(Vector2i(col, row))
		return
	for team in flags.size():
		var flag := flags[team]
		# First damage to any of this team's flag houses: if it is the real one and moves remain, the flag slips
		# away to another intact house instead of being exposed. Every first hit uses up a move.
		var here := Vector2i(col, row)
		if here in world.flag_buildings[team] and world.cell_stage(col, row) >= MapWorld.Stage.DAMAGED and not flag["seen"].has(here):
			flag["seen"][here] = true
			if here == flag["building"] and flag["state"] == "hidden" and flag["relocations"] >= 0:
				var others: Array = world.flag_buildings[team].filter(func(b: Vector2i) -> bool: return b != here and world.cell_stage(b.x, b.y) == MapWorld.Stage.INTACT)
				if not others.is_empty():
					flag["building"] = others[randi() % others.size()]
					var nb: Vector2i = flag["building"]
					flag["pos"] = world.cell_center(nb.x, nb.y)
			flag["relocations"] -= 1
		if Vector2i(col, row) == flag["building"] and world.cell_stage(col, row) == MapWorld.Stage.DESTROYED:
			# The real flag house falls: a choir (decoys stay silent).
			var sound_pos := world.cell_center(col, row)
			var sound_at := MapWorld.to_3d(sound_pos.x, sound_pos.y)
			_after(0.14, func() -> void: _sfx_all("hallelujah", null, sound_at))
			_flag_look(team, world.cell_center(col, row))
		if Vector2i(col, row) == flag["building"] and flag["state"] == "hidden" and world.cell_stage(col, row) >= MapWorld.Stage.DAMAGED:
			flag["state"] = "ground"
			var sound_pos := world.cell_center(col, row)
			_sfx_all("DING", null, MapWorld.to_3d(sound_pos.x, sound_pos.y))


## Original `sub_419390`: when the real flag house falls, the attacker's camera looks at the flag for 120 ticks, if
## their vehicle is within 320 px (40 units, `sub_4270B0`). Only that player's view moves.
func _flag_look(flag_team: int, at: Vector2) -> void:
	for seat in seats:
		if same_team(seat.team, flag_team) or seat.vehicle == null or not is_instance_valid(seat.vehicle):
			continue
		if Vector2(seat.vehicle.x, seat.vehicle.z).distance_to(at) >= 320.0 / MapWorld.PX_PER_WORLD:
			continue
		if seat.view:
			if _fog == null or not _fog.private_online or _fog.is_explored(at):
				seat.view.camera.look_at_for(MapWorld.to_3d(at.x, at.y))
		elif mode == Mode.HOST and net_ready:
			_to_client("net_flag_look", [seat.slot, at])


@rpc("authority", "call_remote", "reliable")
func net_flag_look(slot: int, at: Vector2, epoch: int = 0) -> void:
	if round_closed or epoch != online_round:
		return
	if _late(net_flag_look.bind(slot, at, epoch)):
		return
	if _fog and _fog.private_online and not _fog.is_explored(at):
		return
	for seat in seats:
		if seat.slot == slot and seat.view:
			seat.view.camera.look_at_for(MapWorld.to_3d(at.x, at.y))


## A jeep leaving play (destroyed, or down the lift) lets go of what it carries (web `releaseCarriedFlag`): the
## enemy flag drops where it stands, our own flag is hidden again at home.
func _release_flag(seat: Seat) -> void:
	var v := seat.vehicle
	if v == null:
		return
	if war:
		war.release_flag(seat)
		return
	for team in flags.size():
		var flag := flags[team]
		if flag["state"] != "carried" or flag["carrier"] != seat.slot:
			continue
		flag["carrier"] = -1
		if same_team(team, seat.team):
			_rehide_flag(team)
		else:
			flag["state"] = "ground"
			flag["pos"] = Vector2(v.x, v.z)
	v.carrying_flag = false
	v.carrying_own_flag = false


## A flag showing in its damaged house can't be taken until the house is destroyed (original, web `stage === 2`).
func flag_locked(team: int) -> bool:
	var flag := flags[team]
	var b: Vector2i = flag["building"]
	return flag["state"] == "ground" and b.x >= 0 and world.cell_stage(b.x, b.y) != MapWorld.Stage.DESTROYED \
			and (flag["pos"] as Vector2).distance_to(world.cell_center(b.x, b.y)) < 0.01


## Whether a round's move meets a flag lying free (the original's flag object, def `0x44DC80`: 8 × 8 px, 0–8 px
## high), for the turrets' tracer (`Turrets.tracer_blocked`), which any object makes fire.
func flag_meets_round(from: Vector3, to: Vector3) -> bool:
	var vol := VolumeDb.object("flag")
	if vol.is_empty():
		return false
	for flag in flags:
		if flag["state"] == "ground" and Projectiles.round_meets_volume(from, to, flag["pos"], 0.0, vol):
			return true
	return false


## Original `sub_419280` (web `rehideFlag`): hide `team`'s flag in a random intact flag house, any of them if none is.
func _rehide_flag(team: int) -> void:
	if war:
		war.rehide(team)
		return
	var all: Array = world.flag_buildings[team]
	var intact := all.filter(func(c: Vector2i) -> bool: return world.cell_stage(c.x, c.y) == MapWorld.Stage.INTACT)
	var pool := intact if not intact.is_empty() else all
	var flag := flags[team]
	if pool.is_empty():
		flag["state"] = "none"
		return
	flag["building"] = pool[randi() % pool.size()]
	var b: Vector2i = flag["building"]
	flag["pos"] = world.cell_center(b.x, b.y)
	flag["state"] = "hidden" if world.cell_stage(b.x, b.y) == MapWorld.Stage.INTACT else "ground"


func in_ceasefire() -> bool:
	return ceasefire_left > 0.0


func _build_quest_ceasefire() -> void:
	if not quest_controls or not is_instance_valid(quest_controls._camera):
		return
	_quest_ceasefire = Label3D.new()
	_quest_ceasefire.name = "CeasefireNotice"
	_quest_ceasefire.position = Vector3(0, 0.3, -1.2)
	_quest_ceasefire.font_size = 32
	_quest_ceasefire.pixel_size = 0.0015
	_quest_ceasefire.modulate = Color(1.0, 0.85, 0.25)
	_quest_ceasefire.outline_size = 8
	_quest_ceasefire.no_depth_test = true
	quest_controls._camera.add_child(_quest_ceasefire)
	var notice := _quest_ceasefire
	tree_exiting.connect(func() -> void:
		if is_instance_valid(notice):
			notice.queue_free())
	_update_quest_ceasefire()


func _update_quest_ceasefire() -> void:
	if not is_instance_valid(_quest_ceasefire):
		return
	_quest_ceasefire.visible = in_ceasefire()
	if _quest_ceasefire.visible:
		var seconds := ceili(ceasefire_left)
		_quest_ceasefire.text = "CEASEFIRE  %d:%02d\nENEMIES CANNOT BE DAMAGED" % [seconds / 60, seconds % 60]


func _tick_ceasefire(dt: float) -> void:
	var was := in_ceasefire()
	if was and result < 0:
		ceasefire_left = maxf(0.0, ceasefire_left - dt)
	projectiles.truce = in_ceasefire()
	turrets.truce = in_ceasefire()
	if was and not in_ceasefire():
		_sfx_all("BEACON")


## Loose flags on water drift (web `updateLooseFlagGroundPositions` / `flagGroundPhysics.ts`; original 0.1 px/tick):
## back toward the last dry place the flag was (carried or lying), else the nearest shore, at up to
## FLAG_DRIFT_SPEED, easing in over the first 2 s afloat. Towing a flag out to sea buys time, not a hiding place.
const FLAG_DRIFT_SPEED := 0.75
const FLAG_SHORE_SEARCH := 40


func _drift_flags(dt: float) -> void:
	for team in flags.size():
		var flag := flags[team]
		var at: Vector2 = flag["pos"]
		if flag["state"] == "carried":
			var carrier: Seat = seats[flag["carrier"]] if flag["carrier"] >= 0 and flag["carrier"] < seats.size() else null
			if carrier and carrier.vehicle:
				at = Vector2(carrier.vehicle.x, carrier.vehicle.z)
		elif flag["state"] != "ground":
			continue
		var wet := world.surface(at.x, at.y) == "water"
		if not wet:
			flag["last_dry"] = at
		if flag["state"] != "ground":
			continue
		flag["water_sec"] = flag["water_sec"] + dt if wet else 0.0
		if not wet:
			continue
		var target: Vector2 = flag["last_dry"]
		if target == Vector2.INF:
			target = _nearest_shore(at)
		var to := target - at
		if target == Vector2.INF or to.length() < 0.01:
			continue
		var ramp := minf(1.0, flag["water_sec"] / 2.0)
		flag["pos"] = at + to.normalized() * minf(to.length(), FLAG_DRIFT_SPEED * ramp * dt)


## Centre of the nearest dry cell (ring search, up to FLAG_SHORE_SEARCH cells out), or Vector2.INF.
func _nearest_shore(at: Vector2) -> Vector2:
	var c0 := world.cell_at(at.x, at.y)
	for r in range(1, FLAG_SHORE_SEARCH + 1):
		var best := Vector2.INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r or not world.in_map(c0.x + dx, c0.y + dy):
					continue
				var p := world.cell_center(c0.x + dx, c0.y + dy)
				if world.surface(p.x, p.y) != "water" and p.distance_to(at) < best.distance_to(at):
					best = p
		if best != Vector2.INF:
			return best
	return Vector2.INF


func _update_flags() -> void:
	if war:
		war.update_flags()
		return
	_drift_flags(get_physics_process_delta_time())
	# The jeep's third button drops a carried flag where it stands.
	for seat in seats:
		var v := seat.vehicle
		var down: bool = seat.state == State.DRIVING and v != null and v.kind == "jeep" and (v.carrying_flag or v.carrying_own_flag) and (seat.ai.last_input if seat.ai else _seat_input(seat)).get("tertiary", false)
		if down and not seat.drop_held:
			for flag in flags:
				if flag["state"] == "carried" and flag["carrier"] == seat.slot:
					flag["state"] = "ground"
					flag["carrier"] = -1
					flag["pos"] = Vector2(v.x, v.z) - Vector2(sin(v.heading), cos(v.heading)) * 2.5
					if v.carrying_own_flag and flag == flags[flag_team(seat.team)]:
						seat.moved_flag = true
					v.carrying_flag = false
					v.carrying_own_flag = false
					seat.drop_cooldown = 1.0
					_sfx_all("CLICK", v.sound_at())
		seat.drop_held = down
		seat.drop_cooldown = maxf(0.0, seat.drop_cooldown - get_physics_process_delta_time())
	for team in flags.size():
		var flag := flags[team]
		if flag["state"] != "ground" or flag_locked(team):
			continue
		for seat in seats:
			var v := seat.vehicle
			if v == null or same_team(v.team, team) or v.kind != "jeep" or v.is_destroyed() or seat.state != State.DRIVING or seat.drop_cooldown > 0.0 \
					or v.carrying_own_flag or in_ceasefire():
				continue
			if Vector2(v.x, v.z).distance_to(flag["pos"]) < FLAG_PICKUP_DIST + v.radius:
				flag["state"] = "carried"
				flag["carrier"] = seat.slot
				v.carrying_flag = true
				_sfx_all("DING", v.sound_at())  # `sub_419980`: on the vehicle that takes it
				_update_music()
				break
	# As in the original (web `updateCaptureTheFlag`): a jeep picks up any exposed flag, the enemy's first. Your own
	# flag rides along with no win and no flag music; drop it somewhere harder to reach (a turret-ringed island), or
	# take it down the lift / lose the jeep and it is hidden again in one of your flag houses.
	for team in flags.size():
		var own := flags[team]
		if own["state"] != "ground" or flag_locked(team):
			continue
		for seat in seats:
			var v := seat.vehicle
			if v == null or not same_team(v.team, team) or v.kind != "jeep" or v.is_destroyed() or seat.state != State.DRIVING \
					or seat.drop_cooldown > 0.0 or v.carrying_flag or v.carrying_own_flag:
				continue
			if Vector2(v.x, v.z).distance_to(own["pos"]) < FLAG_PICKUP_DIST + v.radius:
				own["state"] = "carried"
				own["carrier"] = seat.slot
				v.carrying_own_flag = true
				_sfx_all("CLICK", v.sound_at())
				break
	_place_flag_nodes()


func _place_flag_nodes() -> void:
	if OriginalArt.in_use():
		_place_original_flags()
		return
	_wave_flags()
	for team in flags.size():
		var flag := flags[team]
		var node: Node3D = flag["node"]
		match flag["state"]:
			"ground":
				node.visible = _fog == null or _fog.is_explored(flag["pos"])
				var p: Vector2 = flag["pos"]
				var afloat := world.surface(p.x, p.y) == "water"
				_flag_part(flag, "Foot").visible = not afloat
				var bob := sin(Time.get_ticks_msec() / 400.0 + team) * 0.06 if afloat else 0.0
				node.position = MapWorld.to_3d(p.x, p.y, TerrainView.water_y() + bob if afloat else 0.0)
				node.rotation.y += 0.01
				_mount_flag(flag, false)
			"carried":
				var carrier: Seat = seats[flag["carrier"]] if flag["carrier"] >= 0 and flag["carrier"] < seats.size() else null
				node.visible = carrier != null and carrier.vehicle != null
				if node.visible:
					# On the jeep's right rear corner, low, the cloth streaming back.
					var v := carrier.vehicle
					var ahead := Vector2(sin(v.heading), cos(v.heading))
					var at := Vector2(v.x, v.z) + (Vector2(ahead.y, -ahead.x) * FLAG_MOUNT.x - ahead * FLAG_MOUNT.y) * Models.VEHICLE_SCALE
					node.position = MapWorld.to_3d(at.x, at.y, v.position.y + FLAG_MOUNT_Y)
					# The cloth runs along the node's +x; turn that to the jeep's rear, −(sin h, cos h) on the map.
					node.rotation.y = rotate_toward(node.rotation.y, -_flag_heading(v.heading) - PI / 2, FLAG_TURN)
					_flag_part(flag, "Foot").visible = false
					var flying := v.drive_speed > 0.0
					flag["fly"] = move_toward(_flag_fly(flag), 1.0 if flying else 0.0, FLAG_UNFURL if flying else FLAG_FURL)
					_mount_flag(flag, true)
			_:
				node.visible = false


## The same in the original's pictures (`OriginalSprites.flag`), which wave a picture at a time (`sub_4195A0`): on the
## ground always facing the camera, on a jeep turned along it, 2 px down from where the jeep's own shape starts.
func _place_original_flags() -> void:
	for team in flags.size():
		var flag := flags[team]
		var node := flag["node"] as MeshInstance3D
		var carrier: Seat = seats[flag["carrier"]] if flag["state"] == "carried" and flag["carrier"] >= 0 and flag["carrier"] < seats.size() else null
		var v := carrier.vehicle if carrier else null
		node.visible = (flag["state"] == "ground" or v != null) and (_fog == null or _fog.is_explored(Vector2(v.x, v.z) if v else flag["pos"]))
		if not node.visible:
			flag["frame"] = 0.0  # it starts over
			continue
		flag["frame"] = OriginalSprites.flag_step(flag["frame"], v == null or v.drive_speed > 0.0)
		node.mesh = OriginalSprites.flag(int(flag.get("owner", team)), int(flag["frame"]), v != null)
		if v == null:
			node.transform = Transform3D(Basis.IDENTITY, MapWorld.to_3d(flag["pos"].x, flag["pos"].y, 0.0))
			continue
		var size := Models.VEHICLE_SCALE
		var spot := Vector3(FLAG_MOUNT.x, -2.0 / MapWorld.PX_PER_WORLD, FLAG_MOUNT.y) * size
		node.position = v.position + spot.rotated(Vector3.UP, -v.heading)
		node.scale = Vector3.ONE * size
		node.rotation.y = rotate_toward(node.rotation.y, -_flag_heading(v.heading), FLAG_TURN)


## Where a jeep carries a flag: right and back of its middle (`dword_447F00`: 3.75, 6.75 px), before the model's scale,
## and how high the (shortened) pole starts.
const FLAG_MOUNT := Vector2(3.75, 6.75) / MapWorld.PX_PER_WORLD
const FLAG_MOUNT_Y := 0.4
## How far its cloth turns after the jeep in a tick (`sub_4195A0`: 19660 of 0x400000).
const FLAG_TURN := 19660.0 / 0x400000 * TAU
## A carried flag's cloth (length, height) against the one on the ground, and how short it hangs. It flies only while its
## jeep drives forward (`sub_4195A0`: the speed above 0), unfurling over cels 0–4 at 1/6 a tick; otherwise it runs on
## through its last cels to 0, 18 to 54 ticks. Measured beside the running original (DxWnd, 2026-12-19): 0.58 of the
## jeep's length flying, 0.27 hanging.
const FLAG_CARRIED := Vector2(1.37, 0.89)
const FLAG_HANG_LENGTH := 0.55
const FLAG_UNFURL := 1.0 / 24.0
const FLAG_FURL := 1.0 / 36.0


## Cut down for the jeep's corner (the original's cloth there is 2.5–10.5 px up, with no pole to speak of), or at its
## full height again.
func _mount_flag(flag: Dictionary, carried: bool) -> void:
	_flag_part(flag, "Pole").scale.y = 0.42 if carried else 1.0
	var cloth := _flag_part(flag, "Cloth")
	cloth.position.y = 0.75 if carried else 2.5
	if not carried:
		flag["fly"] = 1.0
	cloth.scale = Vector3(FLAG_CARRIED.x * lerpf(FLAG_HANG_LENGTH, 1.0, _flag_fly(flag)), FLAG_CARRIED.y, 1.0) if carried else Vector3.ONE


## How far a flag's cloth is out: 1 flying, 0 hanging in folds. One on the ground always flies.
static func _flag_fly(flag: Dictionary) -> float:
	return flag.get("fly", 1.0)


## A carried flag's heading: its jeep's, but never within 25° of north or south, where the cloth would be seen on
## edge (`sub_4195A0`: kept in 291271–1805880 and 2388423–3903033 of 0x400000).
static func _flag_heading(heading: float) -> float:
	var h := fposmod(heading, TAU)
	var off := deg_to_rad(25.0)
	return clampf(h, off, PI - off) if h < PI else clampf(h, PI + off, TAU - off)


func _make_flag(team: int) -> Node3D:
	if OriginalArt.in_use():
		var picture := MeshInstance3D.new()
		picture.name = "Flag%d" % team
		picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return picture
	var n := Node3D.new()
	n.name = "Flag%d" % team
	var pole := MeshKit.new()
	pole.cylinder(Vector3.ZERO, 0.07, 0.05, 3.0, 6, Models.METAL)
	pole.blob(Vector3(0, 3.05, 0), Vector3.ONE * 0.12, Models.HAZARD, 1, 0.0)
	n.add_child(pole.instance("Pole"))
	var foot := MeshKit.new()
	foot.cylinder(Vector3.ZERO, 0.4, 0.32, 0.14, 8, Models.CONCRETE.darkened(0.2))
	n.add_child(foot.instance("Foot"))
	var cloth := TeamPalette.cloth(team)
	var holder := Node3D.new()
	holder.name = "Cloth"
	holder.position = Vector3(0.05, 2.5, 0)
	n.add_child(holder)
	var parent: Node3D = holder
	for i in 5:
		var seg := Node3D.new()
		seg.position = Vector3(0.0 if i == 0 else 0.26, 0, 0)
		var k := MeshKit.new()
		k.box(Vector3(0.13, 0, 0), Vector3(0.26, 0.9, 0.04), cloth.darkened(0.1 * (i % 2)))
		k.box(Vector3(0.13, 0.43, 0), Vector3(0.26, 0.06, 0.05), Color(0.1, 0.1, 0.1))  # border
		k.box(Vector3(0.13, -0.43, 0), Vector3(0.26, 0.06, 0.05), Color(0.1, 0.1, 0.1))
		if i == 2:
			k.box(Vector3(0.13, 0, 0), Vector3(0.22, 0.34, 0.06), Color(0.97, 0.96, 0.92))  # emblem
			k.box(Vector3(0.13, 0, 0), Vector3(0.1, 0.16, 0.07), cloth)
		seg.add_child(k.instance("Cloth"))
		parent.add_child(seg)
		parent = seg
	return n


## A flag in the look that is in use now, where it was (`relook`).
func _remake_flag(team: int) -> void:
	var flag := flags[team]
	var old := flag["node"] as Node3D
	var node := _make_flag(int(flag.get("owner", team)))
	node.position = old.position
	# The original's picture lies along +z, Open Fire's cloth along +x.
	node.rotation.y = old.rotation.y + PI / 2 * (int(node is MeshInstance3D) - int(old is MeshInstance3D))
	for part in FLAG_PARTS:
		flag.erase(part)
	old.free()
	add_child(node)
	flag["node"] = node


## What a flag's model is made of, by name.
const FLAG_PARTS := ["Pole", "Foot", "Cloth"]


## A part of a flag's model by name, looked up once and kept in the flag's record (not sent online: `_snapshot`).
func _flag_part(flag: Dictionary, part: String) -> Node3D:
	if not flag.has(part):
		flag[part] = (flag["node"] as Node3D).get_node(part)
	return flag[part]


## Wave every flag's cloth (called each frame); one that isn't flying hangs still, in folds and sagging from the pole.
func _wave_flags() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for flag in flags:
		var seg := _flag_part(flag, "Cloth").get_child(0) as Node3D
		var i := 0
		while seg:
			var fly := _flag_fly(flag)
			var fold := (0.6 if i == 0 else 1.2) * (1.0 if i % 2 else -1.0)
			seg.rotation.y = lerpf(fold, sin(t * 6.0 - i * 0.9) * 0.3, fly)
			seg.position.y = 0.0 if i == 0 else lerpf(-0.1, 0.0, fly)
			i += 1
			seg = seg.get_child(1) as Node3D if seg.get_child_count() > 1 else null


# ── presentation ──────────────────────────────────────────────────────────────


## Dust behind vehicles on land, wakes on water, smoke from wrecks. Purely visual, so host and client both run it. The
## original has none of it but the wakes, which are part of its vehicles (`OriginalVehicle`).
func _tick_trails(dt: float) -> void:
	if OriginalArt.in_use():
		return
	_trail_clock += dt
	if _trail_clock < 0.07:
		return
	_trail_clock = 0.0
	for seat in seats:
		var v := seat.vehicle
		if v == null or v.is_destroyed():
			continue
		_damage_smoke(v)
		_exhaust(v)
		if v.kind == "helicopter":
			_downwash(v)
			continue
		var speed := v.horizontal_speed
		var back := Vector2(sin(v.heading), cos(v.heading)) * -v.radius
		var p := Vector2(v.x, v.z) + back + Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4))
		var wake := v.wake_strength()
		if wake > 0.0:
			# Skimming (`Vehicle.skimming`): a bow wave each side while it runs, spray off the back and rings spreading
			# on the water, settling as the wake runs out.
			if wake >= 1.0 and speed > 0.5:
				var side := Vector2(cos(v.heading), -sin(v.heading)) * v.radius * 0.9
				var bow := Vector2(v.x, v.z) + Vector2(sin(v.heading), cos(v.heading)) * v.radius * 0.6
				for sgn in [-1.0, 1.0]:
					var b: Vector2 = bow + side * sgn
					fx.puff(MapWorld.to_3d(b.x, b.y, TerrainView.water_y() + 0.15), 0.3, Color(0.95, 0.99, 1.0, 0.8), 0.45)
			fx.puff(MapWorld.to_3d(p.x, p.y, TerrainView.water_y() + 0.1), 0.45 * wake, Color(0.9, 0.97, 1.0, 0.7), 0.6)
			fx.ripple(MapWorld.to_3d(p.x, p.y, TerrainView.water_y() + 0.04), (1.5 + speed * 0.12) * wake, 1.1)
			continue
		if speed < 2.5:
			continue
		if world.surface(v.x, v.z) == "sand":
			var widths := {"jeep": [0.8, 0.28], "tank": [1.06, 0.56], "asv": [1.08, 0.4]}
			var wd: Array = widths[v.kind]
			track_marks.stamp(v.x - sin(v.heading) * v.radius * 0.6, v.z - cos(v.heading) * v.radius * 0.6, v.heading, wd[0], wd[1], maxf(0.5, speed * 0.075))
			fx.puff(MapWorld.to_3d(p.x, p.y, 0.2), 0.35 + speed * 0.03, Scenery.dust(Color(0.85, 0.72, 0.52, 0.55)), 0.8)
	_wreck_smoke_clock += 1
	if _wreck_smoke_clock % 3 != 0:
		return
	var smoking: Array = wrecks.duplicate()
	for seat in seats:
		if seat.vehicle and seat.vehicle.is_destroyed():
			smoking.append(seat.vehicle)
	for w in smoking:
		if w._smoke_left > 0.0 and not w.drowned:
			w._smoke_left -= 0.21
			# A thin column drifting off downwind, so the wreck itself stays visible.
			fx.puff(MapWorld.to_3d(w.x + randf_range(-0.2, 0.2), w.z + randf_range(-0.2, 0.2), 1.4), 0.35, Color(0.14, 0.13, 0.12, 0.5), 1.8)


## Below half armour a vehicle trails grey smoke; below a quarter it smokes black and flames lick the hull.
func _damage_smoke(v: Vehicle) -> void:
	var frac := v.health / maxf(v.max_health, 1.0)
	if frac >= 0.5:
		return
	var at := MapWorld.to_3d(v.x + randf_range(-0.3, 0.3), v.z + randf_range(-0.3, 0.3), v.altitude + 1.4)
	var dark := frac < 0.25
	fx.puff(at, 0.55 if dark else 0.42, Color(0.12, 0.11, 0.1, 0.8) if dark else Color(0.5, 0.5, 0.5, 0.6), 1.8)
	if dark:
		fx.puff(at + Vector3(randf_range(-0.3, 0.3), -0.4, randf_range(-0.3, 0.3)), 0.35, Color(1.0, 0.5, 0.12, 0.95), 0.35)


## Engine exhaust: dark puffs from the back while the vehicle is speeding up (heavier for tank and ASV).
func _exhaust(v: Vehicle) -> void:
	if v.kind == "helicopter" or v.is_airborne():
		return
	var accelerating := v.drive_speed > v._last_exhaust_speed + 0.05 and v.drive_speed > 0.5
	v._last_exhaust_speed = v.drive_speed
	var moving := absf(v.drive_speed) > 0.5
	var chance := 0.9 if accelerating else (0.35 if moving else 0.08)
	if v.kind == "jeep":
		chance *= 0.5
	if randf() > chance:
		return
	var fp: Array = Vehicle.FOOTPRINT[v.kind]
	var back := Vector2(sin(v.heading), cos(v.heading)) * -float(fp[1])
	var side := Vector2(cos(v.heading), -sin(v.heading)) * (0.45 if v.kind != "jeep" else 0.5)
	var p := Vector2(v.x, v.z) + back + side * (1.0 if randf() < 0.5 else -1.0)
	var heavy := v.kind != "jeep"
	var a := 0.7 if accelerating else 0.45
	fx.puff(MapWorld.to_3d(p.x, p.y, 1.3 if heavy else 0.9), 0.4 if heavy else 0.28, Color(0.1, 0.1, 0.11, a), 1.3)


## Rotor wash: dust (or spray over water) blown outward from under a running helicopter.
func _downwash(v: Vehicle) -> void:
	if v._rotor_speed < 2.0 or v.altitude > Vehicle.HELI_CRUISE_ALTITUDE + 0.5:
		return
	var wet := world.water_level(v.x, v.z) > 0
	for i in 2:
		var a := randf() * TAU
		var r := randf_range(1.5, 3.2)
		var y := TerrainView.water_y() + 0.1 if wet else 0.15
		var c := Color(0.9, 0.96, 1.0, 0.55) if wet else Scenery.dust(Color(0.86, 0.74, 0.55, 0.35))
		fx.puff(MapWorld.to_3d(v.x + cos(a) * r, v.z + sin(a) * r, y), 0.4, c, 0.7)


## Gates lift for their own side's ground vehicles close by (GATEMOVE while moving). Runs on host and client
## alike from vehicle positions, so the sound is local only. Only gates with a ground vehicle near (GATE_NEAR covers the
## widest reach, 3.6 + 1.2 + 0.25) or that are open get looked at: a far, shut gate stays shut.
const GATE_NEAR := 6.0
## Each gate as [cell, team, centre] (neither changes), and the gates last told to open.
var _gate_list: Array = []
var _gates_open := {}


func _update_gates() -> void:
	world.tick_gates()  # what soldiers meet of a gate (`MapWorld.man_cell_hit`, `gate_leaves`)
	if _gate_list.size() != world.gates.size():
		_gate_list.clear()
		for cell in world.gates:
			_gate_list.append([cell, world.cell_owner(cell.x, cell.y), world.cell_center(cell.x, cell.y)])
	var ground: Array[Vehicle] = []
	for seat in seats:
		var v := seat.vehicle
		if v and not v.is_destroyed() and not v.is_airborne():
			ground.append(v)
	for g in _gate_list:
		var cell: Vector2i = g[0]
		var c: Vector2 = g[2]
		var near := _gates_open.has(cell)
		if not near:
			for v in ground:
				if absf(v.x - c.x) < GATE_NEAR and absf(v.z - c.y) < GATE_NEAR:
					near = true
					break
		if not near:
			continue
		if world.cell_stage(cell.x, cell.y) == MapWorld.Stage.DESTROYED:
			_gates_open.erase(cell)
			continue
		var gate_team: int = g[1]
		var open := false
		for v in ground:
			if same_team(v.team, gate_team) and Vector2(v.x, v.z).distance_to(c) < 3.6 + v.radius + 0.25:
				open = true
		if open:
			_gates_open[cell] = true
			world.gate_opened(cell)
		elif _gates_open.erase(cell):
			world.gate_shut(cell)
		if terrain.set_gate_open(cell, open):
			audio.play("GATEMOVE", MapWorld.to_3d(c.x, c.y))  # `sub_418EF0`: on the gate, heard by its distance


## For the original follow camera (`sub_40A580`, squared px as `sub_4270E0` measures): the nearest drone of the other
## side to `seat`'s view (`dword_452CF8`, kept by the drones' tick), or the other side's helicopter to `seat`'s
## vehicle when that is nearer. INF with neither.
func _air_threat_px2(seat: Seat) -> float:
	var best := hazards.nearest_drone_px2(1 - seat.team if seat.team < 2 else 0, seat.view.camera.view_origin_px())
	var v := seat.vehicle
	if v == null or not is_instance_valid(v):
		return best
	for other in seats:
		var heli := other.vehicle
		if same_team(other.team, seat.team) or heli == null or not is_instance_valid(heli) or heli.kind != "helicopter" or heli.is_destroyed():
			continue
		var gap := Vector2(heli.x - v.x, v.z - heli.z) * MapWorld.PX_PER_WORLD
		best = minf(best, floorf(gap.x) * floorf(gap.x) + floorf(gap.y) * floorf(gap.y))
	return best


## The seat's bunker pad while its vehicle rides the lift (the original's lift object, type 5): the hatch's halves
## slid aside (`Vehicle.hatch_slide_px`) and the deck under the vehicle, both by how far down the vehicle is, so a
## guest shows them from the host's snapshots alike. Off the lift the pad is shut and there is no deck: up, the deck
## is the hatch.
func _update_hatch(seat: Seat) -> void:
	var v := seat.vehicle
	if team_match():
		for other in seats:
			if same_team(other.team, seat.team) and other.pad == seat.pad and other.vehicle and other.vehicle.on_lift():
				v = other.vehicle
				break
	if v == null or not is_instance_valid(v) or not v.on_lift():
		terrain.set_pad_lift(seat.pad, 0.0, -1.0)
	else:
		terrain.set_pad_lift(seat.pad, v.hatch_slide_px(), v.lift_drop())


func _update_views() -> void:
	_update_quest_ceasefire()
	_tick_trails(get_physics_process_delta_time())
	_update_gates()
	var war_pads := {}
	for seat in seats:
		if seat.has_pad:
			if war:
				var point: int = war.picks[seat.slot]
				var owner: int = war.rules.points[seat.team][point]["unit"] if point >= 0 else -1
				if (owner >= 0 and owner != seat.slot) or war_pads.has(seat.pad):
					continue
				war_pads[seat.pad] = true
			# Lit while a fire button would take the vehicle down, so never on the lift: the original draws its deck
			# and hatch halves in the one dark shade (cels 829 / 830 and 822–825).
			var lit := _can_go_down(seat) or (seat.vehicle != null and seat.vehicle.is_landing() and seat.state == State.DRIVING)
			if team_match():
				lit = lit or seats.any(func(other: Seat) -> bool: return same_team(other.team, seat.team) and other.pad == seat.pad and _can_go_down(other))
			terrain.set_pad_lit(seat.pad, lit)
			_update_hatch(seat)
	for seat in seats:
		var view := seat.view
		if view == null:
			continue
		view.camera.air_threat_px2 = _air_threat_px2(seat)
		if seat.state == State.POOL or seat.state == State.LAUNCHING:
			var display_lives := seat.lives
			if team_match() and seat.state == State.LAUNCHING and seat.fleet_reserved:
				display_lives = seat.lives.duplicate()
				display_lives[seat.launch_kind] += 1
			view.show_pool(display_lives, seat.sel, seat.pool_msg)
		elif seat.vehicle:
			view.hide_pool()
			view.camera.target = seat.vehicle
			view.update_vehicle(seat.vehicle)
			view.bar.set_beacon(_beacon(seat))
		# Radar markers, as the remake: bunkers as rings, exposed flags, vehicles as squares (helicopter a plus).
		# The other player's bunker and vehicle only show in two-player games.
		var m: Array = []
		for other in seats:
			if other.has_pad and (other == seat or seats.size() > 1):
				m.append({"pos": other.pad, "type": "bunker", "team": other.team})
		for team in flags.size():
			var flag := flags[team]
			if flag["state"] == "ground":
				var owner: int = flag.get("owner", team)
				m.append({"pos": flag["pos"], "type": "flag", "team": owner, "own": same_team(owner, seat.team)})
		if war:
			for team in 2:
				m.append({"pos": war.layout["home"][team], "type": "bunker", "team": team})
		for other in seats:
			if other.vehicle and not other.vehicle.is_destroyed() and (other == seat or seats.size() > 1):
				m.append({"pos": Vector2(other.vehicle.x, other.vehicle.z), "type": "heli" if other.vehicle.kind == "helicopter" else "vehicle", "team": other.team})
		for d in hazards._drones:
			m.append({"pos": d["pos"], "type": "drone", "team": 0})
		if _fog and _fog.private_online:
			m = m.filter(func(marker: Dictionary) -> bool: return _fog.is_explored(marker["pos"]))
		view.minimap.markers = m
		var them := Vector2.INF
		for other in seats:
			if other != seat and not same_team(other.team, seat.team) and other.vehicle and not other.vehicle.is_destroyed():
				var other_at := Vector2(other.vehicle.x, other.vehicle.z)
				if _fog == null or not _fog.private_online or _fog.is_explored(other_at):
					var nearer := seats.size() <= 2 or them == Vector2.INF or seat.vehicle == null \
							or other_at.distance_to(Vector2(seat.vehicle.x, seat.vehicle.z)) < them.distance_to(Vector2(seat.vehicle.x, seat.vehicle.z))
					if nearer:
						them = other_at
		if seat.vehicle and seat.vehicle.rising <= 0.0 and not seat.vehicle.is_destroyed():
			view.minimap.aim(seat.vehicle.kind, Vector2(seat.vehicle.x, seat.vehicle.z), them)
		else:
			view.minimap.stop_aiming()
	_update_ears()
	_hold_loops(result < 0)
	if _fog:
		for seat in seats:
			var local_team := seats[local_slot].team if war else (0 if mode == Mode.HOST else local_slot)
			if (seat.local or ((team_match() or war != null) and same_team(seat.team, local_team))) and seat.vehicle and not seat.vehicle.is_destroyed():
				_fog.reveal(Vector2(seat.vehicle.x, seat.vehicle.z),
					FogOfWar.HELI_SIGHT_RADIUS if seat.vehicle.kind == "helicopter" else FogOfWar.SIGHT_RADIUS, seat.slot)


## Where this screen hears from (`Audio.set_ears`), each frame: one view hears with two ears ten px either side of its
## point (`dword_44A0D0`); two views (hotseat) one ear each, the left pane's on the left speaker (`sub_40F2A0`,
## `sub_40F2E0`).
func _update_ears() -> void:
	if quest_controls != null:
		# The hidden desktop camera follows room-space geometry; sound sources stay in map coordinates.
		for seat in seats:
			if not seat.local:
				continue
			var at := MapWorld.to_3d(seat.pad.x, seat.pad.y)
			var vehicle := seat.vehicle
			if is_instance_valid(vehicle) and not vehicle.is_destroyed() and seat.state in [State.LAUNCHING, State.DRIVING, State.LOWERING]:
				at = vehicle.sound_at()
			var ear := SoundMix.px(at)
			var spread := Vector3(SoundMix.EAR_SPREAD_PX, 0.0, 0.0)
			audio.set_ears(ear - spread, ear + spread)
			return
		audio.set_ears(null, null)
		return
	var views: Array[FollowCamera] = []
	for seat in seats:
		if seat.view:
			views.append(seat.view.camera)
	views.sort_custom(func(a: FollowCamera, b: FollowCamera) -> bool: return a.pane < b.pane)
	if views.size() >= 2:
		audio.set_ears(views[0].ear_px(), views[1].ear_px())
	elif views.size() == 1:
		var e := views[0].ear_px()
		var spread := Vector3(SoundMix.EAR_SPREAD_PX, 0.0, 0.0)
		audio.set_ears(e - spread, e + spread)
	else:
		audio.set_ears(null, null)


## The drones' hum: where each ear hears it from (Godot points), kept from frame to frame as the original keeps them.
var _hum_left := Vector3.ZERO
var _hum_right := Vector3.ZERO


## The loops (`Audio.hold`), each frame while `on` (they fall silent when the match is decided, `_win`): every
## vehicle's engine where it is (from when it runs, `Vehicle.engine_on`), the tank's and the ASV's tread and the jeep's
## idle (`sub_41D8C0`) or the helicopter's rotor (`sub_41D320`, its rate `sub_41D910`), heard by every ear by
## its distance; and while any drone flies, their hum (`sub_433400`): one sound, each ear hearing it from the drone
## nearest its own view (`sub_432DA0`, below).
func _hold_loops(on: bool) -> void:
	for seat in seats:
		var v := seat.vehicle
		var key := "engine:%d" % seat.slot
		if not on or v == null or v.is_destroyed() or not v.engine_on():
			audio.hold(key, "")
		elif v.kind == "helicopter":
			audio.hold(key, "HELI", v.sound_at(), v.rotor_pitch())
		else:
			audio.hold(key, ENGINE[v.kind][0], v.sound_at(), engine_pitch(v))
	var audible_drones := hazards._drones
	if _fog and _fog.private_online:
		audible_drones = hazards._drones.filter(func(d: Dictionary) -> bool: return _fog.is_explored(d["pos"]))
	if not on or audible_drones.is_empty():
		audio.hold("drones", "")
		return
	if quest_controls != null:
		var ear: Variant = audio.mix.ears[0]
		if ear == null:
			audio.hold("drones", "")
			return
		var nearest := INF
		for drone in audible_drones:
			var p: Vector2 = drone["pos"]
			var at := MapWorld.to_3d(p.x, p.y, Hazards.DRONE_ALTITUDE)
			var distance := SoundMix.px(at).distance_squared_to(ear)
			if distance < nearest:
				nearest = distance
				_hum_left = at
		audio.hold("drones", "DRONE", _hum_left)
		return
	var views: Array[FollowCamera] = []
	for seat in seats:
		if seat.view:
			views.append(seat.view.camera)
	views.sort_custom(func(a: FollowCamera, b: FollowCamera) -> bool: return a.pane < b.pane)
	if not audio.is_holding("drones"):
		var first: Vector2 = audible_drones[0]["pos"]
		_hum_left = MapWorld.to_3d(first.x, first.y, Hazards.DRONE_ALTITUDE)
		_hum_right = _hum_left
	# `sub_432DA0`, as each drone ticks: the left ear's source is the drone nearest the first view's point. The second
	# view's takes a drone nearer to it than the nearest yet is to the first view (the original compares with the
	# wrong one), so it can lag behind.
	var best := INF
	for d in audible_drones:
		var p: Vector2 = d["pos"]
		var at := MapWorld.to_3d(p.x, p.y, Hazards.DRONE_ALTITUDE)
		var px := Vector2(at.x, at.z) * MapWorld.PX_PER_WORLD
		if views.is_empty():
			_hum_left = at
			break
		var near := px.distance_squared_to(views[0].view_origin_px())
		if near < best:
			best = near
			_hum_left = at
		if views.size() > 1 and px.distance_squared_to(views[1].view_origin_px()) < best:
			_hum_right = at
	audio.hold("drones", "DRONE", _hum_left, 1.0, _hum_right if views.size() > 1 else null)


## Engine loops (the vehicle def's +576 record, `_hold_loops`): [sample, low Hz, high Hz] (def +580 / +584).
const ENGINE := {
	"tank": ["TREAD", 1263.0, 4458.0],
	"asv": ["TREAD", 1263.0, 4458.0],
	"jeep": ["JEEPIDLE", 7058.0, 14860.0],
}


## `sub_41D8C0`: low + |speed| × (high − low) Hz, speed in px/tick (1 px/tick = 7.5 wu/s), against the samples' own
## 11025 Hz.
static func engine_pitch(v: Vehicle) -> float:
	var e: Array = ENGINE.get(v.kind, ["", 11025.0, 11025.0])
	var px_per_tick := v.horizontal_speed * MapWorld.PX_PER_WORLD / 60.0
	return (float(e[1]) + px_per_tick * (float(e[2]) - float(e[1]))) / 11025.0


## Music keys per vehicle (`Audio`, `OriginalImport.MUSIC`): each vehicle's own piece, as in the original.
## How near an enemy vehicle brings in the tank's climax (the original's test, `sub_4270E0` < 0x4000).
const MUSIC_NEAR := 16.0
const VEHICLE_MUSIC := {"tank": "tank", "jeep": "jeep", "asv": "asv", "helicopter": "heli"}
## The lost count whose ending has played, per local seat slot.
var _ending_played := {}


## The music for what the players at this screen are doing (`sub_411D80` / `sub_411EB0`): their vehicle's piece, the
## William Tell gallop while one carries a flag, the motor pool's otherwise. A lost vehicle's piece plays its own
## ending first (the "… Death" cues).
func _update_music() -> void:
	if result >= 0:
		return
	var key := "pool"
	for seat in seats:
		if seat.local and seat.state == State.DRIVING and seat.vehicle:
			key = "flag" if seat.vehicle.carrying_flag else VEHICLE_MUSIC[seat.vehicle.kind]
			if mode != Mode.HOTSEAT or seat.vehicle.carrying_flag:
				break
	for seat in seats:
		if seat.local and seat.state == State.DEAD and _ending_played.get(seat.slot, 0) != seat.lost:
			_ending_played[seat.slot] = seat.lost
			if VEHICLE_MUSIC.has(seat.dead_kind):
				audio.once(VEHICLE_MUSIC[seat.dead_kind] + "_death")
	audio.music(key, _music_start(key))


## Where the original enters a vehicle's piece (`sub_411EB0`): the tank's Mars at mark 8 or 9 by chance, at mark 10,
## its climax, while a flag is carried or an enemy vehicle is near; the helicopter's Valkyries at mark 1 or 2.
func _music_start(key: String) -> float:
	match key:
		"tank":
			var hot := flags.any(func(f: Dictionary) -> bool: return int(f["carrier"]) >= 0)
			for seat in seats:
				for other in seats:
					if seat.local and not same_team(other.team, seat.team) and seat.vehicle and other.vehicle and not other.vehicle.is_destroyed():
						hot = hot or Vector2(seat.vehicle.x, seat.vehicle.z).distance_to(Vector2(other.vehicle.x, other.vehicle.z)) < MUSIC_NEAR
			return OriginalImport.seconds_in("tank", 10 if hot else (8 if randf() < 0.5 else 9))
		"heli":
			return OriginalImport.seconds_in("heli", 1 if randf() < 0.5 else 2)
	return 0.0


## A destroyed vehicle leaves the seat (back to the motor pool) and stays on the map as a wreck until WRECK_LIFE after
## it was destroyed (`age`: seconds since then). Drowned vehicles are gone at once.
func _add_wreck(v: Vehicle, age: float) -> void:
	if v.drowned or age >= WRECK_LIFE:
		v.queue_free()
		return
	v.set_meta("wreck_age", age)
	wrecks.append(v)


func _age_wrecks(dt: float) -> void:
	for i in range(wrecks.size() - 1, -1, -1):
		var w := wrecks[i]
		var age: float = w.get_meta("wreck_age", 0.0) + dt
		w.set_meta("wreck_age", age)
		if age >= WRECK_LIFE:
			wrecks.remove_at(i)
			w.queue_free()


## Wreck → skull screen (with the laugh) → motor pool, on the original's clock.
func _tick_death(seat: Seat, dt: float) -> void:
	var seq_start := DEATH_SEQ_START_HELI if seat.dead_kind == "helicopter" else DEATH_SEQ_START
	var before := seat.dead_elapsed
	seat.dead_elapsed += dt
	_death_presentation(seat, before, seat.dead_elapsed)
	if seat.dead_elapsed >= seq_start + DEATH_TO_POOL and seat.vehicle:
		_add_wreck(seat.vehicle, seat.dead_elapsed)
		seat.vehicle = null
		if seat.view:
			seat.view.death.hide_death()
		_enter_pool(seat, "Vehicle lost. Choose another.")


## Skull screen (the view turning home behind it) and laugh at their moments (also driven on the online client from
## the host's clock).
func _death_presentation(seat: Seat, before: float, now: float) -> void:
	var seq_start := DEATH_SEQ_START_HELI if seat.dead_kind == "helicopter" else DEATH_SEQ_START
	if before < seq_start and now >= seq_start and seat.view:
		var total: int = seat.start_lives.get(seat.dead_kind, 0)
		var deployed := 0
		if team_match():
			for other in seats:
				if same_team(other.team, seat.team) and other.fleet_reserved and other.launch_kind == seat.dead_kind:
					deployed += 1
		seat.view.death.show_death(seat.dead_kind, total, total - int(seat.lives.get(seat.dead_kind, 0)) - deployed)
		if seat.has_pad:
			seat.view.camera.look_home(seat.pad)
	if before < seq_start + DEATH_LAUGH and now >= seq_start + DEATH_LAUGH:
		if seat.view:
			seat.view.death.laugh()
		if seat.local:
			audio.play("LAUGH")


## Jeep dash beacon (`jeepBeacon.ts`, original `sub_41C3E0`): green while facing the exposed enemy flag (±90°),
## else red while facing your own bunker; dead-on the flag (±11.25°) pings BEACON once per lock.
func _beacon(seat: Seat) -> String:
	var v := seat.vehicle
	if v == null or v.kind != "jeep" or v.is_destroyed():
		seat.beacon_locked = false
		return "off"
	var fwd := Vector2(sin(v.heading), cos(v.heading))
	var here := Vector2(v.x, v.z)
	var enemy := _enemy_flag(seat, true)
	if enemy.get("state", "") == "ground" and (_fog == null or not _fog.private_online or _fog.is_explored(enemy["pos"])):
		var to: Vector2 = enemy["pos"] - here
		var dot := fwd.dot(to.normalized()) if to.length() > 0.01 else 1.0
		if dot > 0.0:
			var locked := dot >= cos(deg_to_rad(11.25))
			if locked and not seat.beacon_locked:
				_sfx_seat(seat, "BEACON")
			seat.beacon_locked = locked
			return "flag_locked" if locked else "flag"
	seat.beacon_locked = false
	if seat.has_pad:
		var tb := seat.pad - here
		if tb.length() < 0.01 or fwd.dot(tb.normalized()) > 0.0:
			return "bunker"
	return "off"


## The flag `seat` is after: the other side's, or with more sides the nearest one (`exposed`: of those showing and
## known to this player). Empty when none qualifies.
func _enemy_flag(seat: Seat, exposed := false) -> Dictionary:
	if flags.size() <= 2:
		return flags[1 - seat.team]
	var from := Vector2(seat.vehicle.x, seat.vehicle.z) if seat.vehicle else seat.pad
	var best := {}
	for team in flags.size():
		var flag := flags[team]
		if same_team(int(flag.get("owner", team)), seat.team) or flag["state"] == "none":
			continue
		if exposed and (flag["state"] != "ground" or (_fog and _fog.private_online and not _fog.is_explored(flag["pos"]))):
			continue
		if best.is_empty() or from.distance_to(flag["pos"]) < from.distance_to(best["pos"]):
			best = flag
	return best


## Shake every local view whose vehicle is near a blast (distance in world units).
func _shake_near(at: Vector2, amount: float, reach: float = 22.0) -> void:
	if _fog and _fog.private_online and not _fog.is_explored(at):
		return
	for seat in seats:
		if seat.view == null or seat.vehicle == null:
			continue
		var d := at.distance_to(Vector2(seat.vehicle.x, seat.vehicle.z))
		if d < reach:
			seat.view.camera.shake(amount * (1.0 - d / reach))


## A sound for everyone: where it happens (`at`, a world point, heard by each ear by its distance; `Audio.play`), or flat
## for null. Online, the guest hears it from its own view.
func _sfx_all(name_: String, at: Variant = null, visibility_at: Variant = null) -> void:
	if Audio.allows_position(visibility_at):
		audio.play(name_, at)
	if mode == Mode.HOST and net_ready:
		if _fog and _fog.private_online and visibility_at != null:
			_to_client("net_sfx", [name_, at, visibility_at])
		else:
			_to_client("net_sfx", [name_, at])


## A flat sound for `seat`'s player alone: the bunker's clicks and lift, the beacon's lock.
func _sfx_seat(seat: Seat, name_: String) -> void:
	if seat.local:
		audio.play(name_)
	elif mode == Mode.HOST and net_ready:
		if seats.size() <= 2:
			_to_client("net_sfx", [name_])
		else:
			var peer = peer_slots.find_key(seat.slot)
			if peer != null and peer in multiplayer.get_peers():
				rpc_id(peer, "net_sfx", name_, null, null, online_round)


## Whether a match on the map with this id can earn medals and count towards them: not a self-made map ("custom:":
## it could be built to be trivial), nor a random one set to be easier than the usual (light defences or a large
## fleet: `MapGenerator.eased`; its id says so, here and on an online guest's side).
static func medals_count(id: String) -> bool:
	if id.begins_with("custom:") or id.begins_with("war:"):
		return false
	if id.begins_with("random:"):
		return not MapGenerator.eased(MapGenerator.options_from(id.split(":").slice(2)))
	return true


## Achievements count for a human player at this screen (not autoplay smoke tests, not the other side online), on a
## map where medals count (`medals_count`). A generated map ("random:") or an editor test drive ("custom:") keeps
## no best times.
func _unlisted_map() -> bool:
	var id := str(map_entry.get("id", ""))
	return id.begins_with("random:") or id.begins_with("custom:") or id.begins_with("war:")


func _counts_for_achievements(team: int) -> bool:
	if autoplay or not medals_count(str(map_entry.get("id", ""))):
		return false
	for seat in seats:
		if seat.local and seat.team == team:
			return true
	return false


func _win(team: int) -> void:
	if result >= 0:
		return
	team = flag_team(team)
	result = team
	if _win_reason == "":
		_win_reason = "flag"
	_hold_loops(false)
	var won_locally := false
	for seat in seats:
		if seat.view:
			seat.view.hide_pool()
			won_locally = won_locally or same_team(seat.team, team)
	var title := "VICTORY" if won_locally else "DEFEAT"
	if mode == Mode.HOTSEAT:
		title = "%s WINS" % seats[team].name.to_upper()
	var team_name: String = seats[team].name if seats.size() > team else TeamPalette.team_name(team)
	var subtitle := ("%s brought the enemy flag home." % team_name) if _win_reason == "flag" else ("%s wins: the other side ran out of vehicles." % team_name)
	if seats.size() > 2:
		subtitle = ("%s brought an enemy flag home first." % team_name) if _win_reason == "flag" else ("%s wins: the last side standing." % team_name)
	if team_match():
		subtitle = ("%s brought the enemy flag to its shared base." % team_title(team)) if _win_reason == "flag" else ("%s wins: the other team cannot continue." % team_title(team))
	if mode == Mode.SOLO:
		subtitle = "You brought the enemy flag home." if won_locally else "You ran out of vehicles."
	if war:
		subtitle = "%s wins: %s." % [WarRuntime.title(team),
			{"flag": "an enemy flag returned home", "objectives": "all three enemy flag buildings destroyed",
			"vehicles": "the enemy's field units and reserve exhausted"}[_win_reason]]
	var rows: Array = []
	for seat in seats:
		var who := seat.name if mode == Mode.SOLO else ("%s (%s)" % [seat.name, TeamPalette.team_name(seat.team)])
		if team_match():
			who += " · " + team_title(seat.team)
		rows.append({"name": who, "color": TeamPalette.ui(seat.team), "lost": seat.lost, "structures": seat.structures})
	if war:
		rows.clear()
		for seat in seats:
			if not war.rules.roster[seat.slot]["bot"]:
				rows.append({"name": seat.name, "color": TeamPalette.ui(seat.team), "lost": seat.lost, "structures": seat.structures})
		for side in 2:
			var lost := 0
			var structures := 0
			for seat in seats:
				if seat.team == side and war.rules.roster[seat.slot]["bot"]:
					lost += seat.lost
					structures += seat.structures
			rows.append({"name": WarRuntime.title(side) + " bots", "color": TeamPalette.ui(side), "lost": lost, "structures": structures})
	var minutes := _match_time / 60.0
	# Best times (`playerProgress.ts`): only a flag win by someone at this screen in solo, computer or hotseat play.
	var new_best := false
	var listed_map := not _unlisted_map()  # generated and editor maps keep no best times
	if listed_map and _win_reason == "flag" and (mode == Mode.HOTSEAT or (mode in [Mode.SOLO, Mode.VS_CPU] and won_locally)):
		new_best = Progress.record_win(str(map_entry["id"]), minutes * 60.0)
	if new_best:
		subtitle += "\nNew best time: %s" % Progress.format_time(minutes * 60.0)
	if _counts_for_achievements(team) or (team_match() and not autoplay and medals_count(str(map_entry.get("id", "")))):
		for seat in seats:
			if seat.local and same_team(seat.team, team):
				Achievements.record_win({
					"mode": {Mode.SOLO: "solo", Mode.HOTSEAT: "hotseat", Mode.VS_CPU: "vs_cpu"}.get(mode, "online"),
					"reason": _win_reason, "seconds": minutes * 60.0, "lives": seat.lives,
					"lost": seat.lost, "kinds_used": seat.kinds_used, "ai": ai_difficulty, "moved_flag": seat.moved_flag,
				})
	Progress.flush()
	_can_continue = mode in [Mode.HOST, Mode.CLIENT] or ((won_locally or mode == Mode.HOTSEAT) and mode in [Mode.SOLO, Mode.HOTSEAT, Mode.VS_CPU])
	var show_end := func() -> void:
		if round_closed:
			return
		var end := EndScreen.new()
		# The winner's banner; after a defeat the local side's, greyed. Medals: what unlocked during this match.
		var victory := won_locally or mode == Mode.HOTSEAT
		end.banner_team = team if victory else 1 - team
		if not victory and seats.size() > 2:
			end.banner_team = seats[local_slot].team if war else (local_slot if mode == Mode.CLIENT else 0)
		end.defeat = not victory
		end.medals = Achievements.match_unlocks()
		end.hall_of_fame_offered = war == null and not hall_of_fame_requested.get_connections().is_empty()
		end.online_match = mode in [Mode.HOST, Mode.CLIENT]
		add_child(end)
		# After a local win, Continue (the default) goes on to the map selector with the next map picked.
		end.setup(title, subtitle, UiTheme.ACCENT if victory else UiTheme.DANGER, rows, minutes, _can_continue)
		end.closed.connect(func() -> void: exit_to_menu.emit())
		end.continued.connect(func() -> void: continue_requested.emit())
		end.hall_of_fame.connect(func() -> void: hall_of_fame_requested.emit())
	# A flag win by someone at this screen plays the level's victory film first (defeat shows the result only).
	if war == null and (won_locally or mode == Mode.HOTSEAT) and _win_reason == "flag" and VictoryClip.available(rfm.difficulty):
		audio.music("")
		var clip := VictoryClip.new()
		add_child(clip)
		clip.setup(rfm.difficulty, quest_controls != null)
		clip.finished.connect(func() -> void:
			if round_closed:
				return
			audio.music("win")
			show_end.call())
		return
	show_end.call()
	audio.music("win" if won_locally or mode == Mode.HOTSEAT else "pool")


func _leave_match() -> void:
	if _can_continue:
		continue_requested.emit()
	else:
		exit_to_menu.emit()


## The pause menu while it is up (null otherwise): the settings page over the paused match hides it meanwhile.
func pause_menu() -> PauseMenu:
	return _pause


func _open_pause() -> void:
	if _pause:
		return
	_pause = PauseMenu.new()
	_pause.can_configure = not configure_requested.get_connections().is_empty()
	_pause.keyboard_hint = quest_controls == null
	add_child(_pause)
	# Online the match keeps running for the other player; locally it freezes.
	var local_only := mode in [Mode.SOLO, Mode.HOTSEAT, Mode.VS_CPU]
	if local_only:
		get_tree().paused = true
	_pause.resumed.connect(func() -> void:
		get_tree().paused = false
		_pause.queue_free()
		_pause = null)
	_pause.quit_requested.connect(func() -> void:
		get_tree().paused = false
		exit_to_menu.emit())
	_pause.configure_requested.connect(func() -> void: configure_requested.emit())
	_pause.music_toggled.connect(audio.toggle_music)


func _exit_tree() -> void:
	get_tree().paused = false
	Progress.flush()  # the match's counters (`Achievements.add_stat`)


# ── network ───────────────────────────────────────────────────────────────────


## Call `method` on every client (reliability comes from the method's @rpc annotation).
func _to_client(method: String, args: Array) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	for peer in multiplayer.get_peers():
		if peer in online_waiting:
			continue
		var params := args.duplicate()
		if method == "net_sfx":
			while params.size() < 3:
				params.append(null)
		callv("rpc_id", [peer, method] + params + [online_round])


func _snapshot() -> Dictionary:
	var s: Array = []
	for seat in seats:
		var vstate: Variant = null  # no vehicle → null (an if, not a ternary: Dictionary and null don't mix)
		if seat.vehicle:
			vstate = seat.vehicle.get_state()
		s.append({"st": seat.state, "pl": seat.pool_light, "l": seat.lives.duplicate(), "fr": seat.fleet_reserved, "sel": seat.sel, "msg": seat.pool_msg, "lk": seat.launch_kind, "nm": seat.name, "lo": seat.lost, "sd": seat.structures, "de": seat.dead_elapsed, "dk": seat.dead_kind, "sl": seat.start_lives, "v": vstate, "ack": seat.input_ack})
	var f: Array = []
	for flag in flags:
		f.append({"s": flag["state"], "p": flag["pos"], "c": flag["carrier"]})
	var snapshot := {"round": online_round, "t": _frame, "seats": s, "flags": f, "proj": projectiles.export_state(), "tur": turrets.export_state(), "tr": troops.export_state(), "hz": hazards.export_state(), "res": result, "rr": _win_reason, "cf": ceasefire_left}
	if war:
		snapshot["war"] = war.snapshot()
	return snapshot


func _client_frame(dt: float) -> void:
	if online_recovering:
		return
	_age_wrecks(dt)
	var seat := seats[local_slot]
	var fresh := _snapshots != _snapshots_seen
	_snapshots_seen = _snapshots
	_snapshot_age = 0 if fresh else _snapshot_age + 1
	var input := {}
	if seat.state != State.DRIVING or _snapshot_age > SILENCE_TICKS:
		# What the host won't play: it drops what comes while the vehicle isn't out, and after a silence the vehicle
		# is taken up from where the host has it then, not from the inputs sent into the silence.
		_input_log.clear()
	if not online_suspended and seat.state == State.DRIVING and seat.vehicle and result < 0:
		if quest_controls:
			input = quest_controls.read_vehicle_input(seat.vehicle)
		elif input_source.is_valid():
			input = input_source.call(seat)
		elif autoplay:
			input = _autopilot(seat)
		else:
			input = Bindings.read_with_pad(seat.bindings, seat.vehicle.kind == "helicopter", seat.gamepad)
		input = sanitize_net_input(input)  # as the host will play it
		_input_seq += 1
		if _snapshot_age <= SILENCE_TICKS:
			_input_log.append([_input_seq, input])
			if _input_log.size() > INPUT_LOG:
				_input_log.pop_front()
		rpc_id(1, "net_input", input, _input_seq, online_round)
	var snap := _client_snapshot
	if snap.is_empty():
		return
	if war:
		_match_time = float(snap["t"]) / Engine.physics_ticks_per_second
		war.apply_snapshot(snap["war"])
	# How many ticks on from this snapshot the host is by now, as near as the guest can tell: the snapshots that got
	# here quickest say how far its tick count runs ahead of ours (`_tick_lead`, let slip slowly so it follows a line
	# that gets slower), and one that took longer is that much older. The vehicles are drawn that far on.
	var host_tick := int(snap.get("t", -1))
	if fresh:
		_tick_lead = maxf(host_tick - _frame, _tick_lead - 0.01)
	var ahead := clampf(_frame + _tick_lead - host_tick, 0.0, AHEAD_TICKS) if host_tick >= 0 else 0.0
	if team_match():
		for i in seats.size():
			seats[i].fleet_reserved = snap["seats"][i].get("fr", false)
			seats[i].launch_kind = snap["seats"][i].get("lk", "")
	for i in seats.size():
		var other := seats[i]
		var data: Dictionary = snap["seats"][i]
		other.lives = war.rules.fleets[other.team] if war else (seats[flag_team(i)].lives if team_match() and flag_team(i) != i else data["l"])
		other.start_lives = data.get("sl", other.start_lives)
		if data["st"] == State.DEAD:
			other.dead_kind = data.get("dk", "")
			var was: float = other.dead_elapsed if other.state == State.DEAD else 0.0
			_death_presentation(other, was, data.get("de", 0.0))
			other.dead_elapsed = data.get("de", 0.0)
		elif other.state == State.DEAD and other.view:
			other.view.death.hide_death()
		other.lost = data.get("lo", 0)
		if data.get("nm", "") != "" and other.name != data["nm"]:
			other.name = data["nm"]
			if other.view:
				other.view.set_player_name(other.name)
		other.structures = data.get("sd", 0)
		other.sel = data["sel"]
		other.pool_light = int(data.get("pl", other.pool_light))
		other.pool_msg = data["msg"]
		var prev_state := other.state
		other.state = data["st"]
		var vs = data["v"]
		if other.view and prev_state != other.state:
			if other.state == State.LAUNCHING:
				other.view.show_pool(other.lives, other.sel, other.pool_msg)
				other.view.pool.play_launch(data["lk"])
			elif other.state == State.POOL and prev_state == State.LAUNCHING:
				other.view.pool.set_active(false)
				other.view.show_pool(other.lives, other.sel, other.pool_msg)
			elif other.state == State.POOL and (prev_state == State.DRIVING or prev_state == State.LOWERING) and other.vehicle and not other.vehicle.is_destroyed():
				other.view.show_pool(other.lives, other.sel, other.pool_msg)
		if other.vehicle and (vs == null or int(vs["id"]) != other.vehicle.deploy_id):
			if other.vehicle.is_destroyed():
				_add_wreck(other.vehicle, DEATH_SEQ_START + DEATH_TO_POOL)
			else:
				other.vehicle.queue_free()
			other.vehicle = null
		if vs != null:
			if other.vehicle == null:
				other.deploys = int(vs["id"])
				other.vehicle = _spawn_vehicle(other, vs["k"])
				other.vehicle.deploy_id = other.deploys
			if i == local_slot and _predictable(other, vs):
				_predict_own(other.vehicle, vs, int(data.get("ack", 0)), input, fresh, dt)
			else:
				other.vehicle.apply_state(vs, dt, host_tick, ahead)
			# Going down, the view fades out as the host's does (`LOWER_FADE_TICK`), by how far down the vehicle is.
			if other.view and other.state == State.LOWERING and (Vehicle.LOWER_TIME - other.vehicle.lowering) * 60.0 >= LOWER_FADE_TICK - 0.5:
				other.view.fade_out()
		if prev_state != other.state:
			_update_music()
	for team in mini(flags.size(), snap["flags"].size()):
		var fd: Dictionary = snap["flags"][team]
		flags[team]["state"] = fd["s"]
		flags[team]["pos"] = fd["p"]
		flags[team]["carrier"] = fd["c"]
	_place_flag_nodes()
	projectiles.vehicles = seats.map(func(s: Seat) -> Vehicle: return s.vehicle).filter(func(v: Vehicle) -> bool: return v != null)
	projectiles.apply_state(snap["proj"], dt)
	turrets.apply_state(snap["tur"])
	troops.apply_state(snap.get("tr", []))
	hazards.apply_state(snap.get("hz", {}))
	ceasefire_left = float(snap.get("cf", 0.0))
	if int(snap["res"]) >= 0 and result < 0:
		_win_reason = snap.get("rr", "flag")
		_win(int(snap["res"]))
	_update_views()


## Whether the guest drives this vehicle of its own ahead of the host: out and under its controls, with the host
## heard from in the last half second. Not on the lift, leaving the pad by itself (`Vehicle.leaving`), or a helicopter
## taking off or landing (those run by themselves: nothing to be ahead with), not a wreck.
func _predictable(seat: Seat, vs: Dictionary) -> bool:
	if not predict_guest or seat.state != State.DRIVING or result >= 0 or _snapshot_age > SILENCE_TICKS:
		return false
	if float(vs["h"]) <= 0.0 or vs["dr"] or float(vs.get("ri", 0.0)) > 0.0 or float(vs.get("lw", 0.0)) > 0.0 or int(vs.get("le", 0)) > 0:
		return false
	return vs["k"] != "helicopter" or (vs["p"] as Vector4).w >= Vehicle.HELI_CRUISE_ALTITUDE


## Guest: its own vehicle, driven here on the tick the key goes down and not a round trip later.
##
## Every input is numbered and kept until the host answers for it: a snapshot says which input the host last drove
## this vehicle with (`ack`). The vehicle is then put where the host has it and the inputs sent since are played over
## it again, which is where the host will have it once they arrive. Between snapshots it just takes this tick's
## input. When the replay lands somewhere else than the vehicle already was (the host skipped or repeated an input, a
## shell pushed things about, the two disagree on what was in the way), the vehicle is there at once and its model
## eases over (`Vehicle.net_offset`). Only the movement is ahead: shots, damage, fuel and the lift stay the host's.
func _predict_own(v: Vehicle, vs: Dictionary, ack: int, input: Dictionary, fresh: bool, dt: float) -> void:
	var others: Array = []
	for seat in seats:
		if seat.vehicle and seat.vehicle != v and not seat.vehicle.drowned:
			others.append(seat.vehicle)
	others.append_array(wrecks)
	v.others = others
	last_correction = 0.0
	last_replayed = 0
	var joined := not v.predicting  # the first tick ahead: the vehicle is still where the host's last word put it
	v.predicting = true
	if not joined:
		v.tick(dt, input)  # this tick as it goes with no word from the host
	if fresh or joined:
		var was := Vector3(v.x, v.z, v.heading)
		while not _input_log.is_empty() and int(_input_log[0][0]) <= ack:
			_acked_input = _input_log.pop_front()[1]
		v.set_state(vs)
		v.set_buttons(_acked_input)
		v.replaying = true
		for entry in _input_log:
			v.tick(dt, entry[1])
		v.replaying = false
		last_replayed = _input_log.size()
		var off := Vector3(was.x - v.x, was.y - v.z, angle_difference(v.heading, was.z))
		last_correction = Vector2(off.x, off.y).length()
		if last_correction > SNAP_DISTANCE:
			v.net_offset = Vector3.ZERO
			v.reset_physics_interpolation()
		else:
			v.net_offset += off
	v.ease_net_offset(dt)
	v.show_state(dt)


## A slow line, played on one machine (`net_lag_ms`): true when `call`, what just came in, has been put aside to run
## later (or lost, if it may be: `lossy`), and the caller should return. The calls run in the order they came, as
## the real line delivers them. The wait is counted in ticks, not on the clock, so a test run faster than real time
## (`--fixed-fps`) has the same line.
func _late(call: Callable, lossy: bool = false) -> bool:
	if net_lag_ms <= 0.0 or _releasing:
		return false
	if lossy and randf() * 100.0 < net_loss:
		return true
	# Milliseconds to ticks; the part of a tick left over becomes a whole one that share of the time.
	var ticks := (net_lag_ms + randf_range(-net_jitter_ms, net_jitter_ms)) * 0.06
	_late_last = maxi(_frame + maxi(int(floorf(ticks + randf())), 0), _late_last)
	_late_calls.append([_late_last, call])
	return true


func _release_late() -> void:
	if _late_calls.is_empty():
		return
	_releasing = true
	while not _late_calls.is_empty() and int(_late_calls[0][0]) <= _frame:
		(_late_calls.pop_front()[1] as Callable).call()
	_releasing = false


@rpc("any_peer", "call_remote", "unreliable_ordered")
func net_input(d: Dictionary, number: int = 0, epoch: int = 0) -> void:
	if round_closed or epoch != online_round:
		return
	# The sender is only known while the call comes in, not when a delayed one runs.
	_take_input(multiplayer.get_remote_sender_id() if is_inside_tree() else 0, d, number)


func _take_input(sender: int, d: Dictionary, number: int) -> void:
	if _late(_take_input.bind(sender, d, number), true):
		return
	var seat := _guest_seat(sender)
	if seat and not seat.suspended and seat.state == State.DRIVING:
		if seat.input_queue.is_empty() or number > int(seat.input_queue[-1][0]):
			seat.input_queue.append([number, sanitize_net_input(d)])


## Online host: the seat `sender` plays, null for none.
func _guest_seat(sender: int) -> Seat:
	if mode != Mode.HOST or seats.size() < 2:
		return null
	if seats.size() == 2 and peer_slots.is_empty():
		return seats[1]
	var slot: int = peer_slots.get(sender, -1)
	return seats[slot] if slot > 0 and slot < seats.size() else null


## A guest's frame input as `Vehicle.tick` expects it: only the known keys, axes clamped to ±1, buttons as bools.
## Anything else (a modified or broken client) can't speed a vehicle past its caps or raise script errors.
static func sanitize_net_input(d: Dictionary) -> Dictionary:
	var out := {}
	for k in ["throttle", "steer", "turret", "strafe"]:
		var v = d.get(k, 0.0)
		out[k] = clampf(float(v), -1.0, 1.0) if (v is float or v is int) and not is_nan(float(v)) else 0.0
	for k in ["primary", "secondary", "tertiary"]:
		var b = d.get(k, false)
		out[k] = b is bool and b
	return out


@rpc("any_peer", "call_remote", "reliable")
func net_pool(action: String, arg: int, epoch: int = 0) -> void:
	if round_closed or epoch != online_round:
		return
	_take_pool(multiplayer.get_remote_sender_id() if is_inside_tree() else 0, action, arg)


func _take_pool(sender: int, action: String, arg: int) -> void:
	if _late(_take_pool.bind(sender, action, arg)):
		return
	if action == "pick" and (arg < 0 or arg >= KINDS.size()):
		return
	var seat := _guest_seat(sender)
	if seat and not seat.suspended:
		pool_action(seat, action, arg)


@rpc("authority", "call_remote", "unreliable_ordered")
func net_snapshot(packed: PackedByteArray, raw_size: int, epoch: int = 0) -> void:
	if round_closed or epoch != online_round:
		return
	if _late(net_snapshot.bind(packed, raw_size, epoch), true):
		return
	if raw_size == 0 and war:
		var part: Variant = bytes_to_var(packed)
		if not part is Dictionary or not part.get("f") is int or not part.get("n") is int \
				or not part.get("i") is int or not part.get("r") is int or not part.get("p") is PackedByteArray \
				or part["n"] < 1 or part["n"] > 256 or part["i"] < 0 or part["i"] >= part["n"] \
				or part["r"] < 1 or part["r"] > 2097152 or part["p"].size() > WAR_SNAPSHOT_CHUNK:
			push_error("Invalid War snapshot chunk.")
			return
		if part["f"] < _war_chunk_frame:
			return
		if part["f"] > _war_chunk_frame:
			_war_chunk_frame = part["f"]
			_war_chunk_count = part["n"]
			_war_chunk_raw_size = part["r"]
			_war_chunks.clear()
		if part["n"] != _war_chunk_count or part["r"] != _war_chunk_raw_size:
			push_error("Inconsistent War snapshot chunks.")
			return
		_war_chunks[part["i"]] = part["p"]
		if _war_chunks.size() != _war_chunk_count:
			return
		packed = PackedByteArray()
		for i in _war_chunk_count:
			packed.append_array(_war_chunks[i])
		raw_size = _war_chunk_raw_size
		_war_chunks.clear()
	var d: Variant = bytes_to_var(packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD))
	if d is Dictionary and int(d.get("round", 0)) == online_round:
		_client_snapshot = d
		_snapshots += 1


## Online guest: the host's follow camera pick (`camera_style`), for this player's view too.
@rpc("authority", "call_remote", "reliable")
func net_camera(style: String, epoch: int = 0) -> void:
	if round_closed or epoch != online_round:
		return
	if _late(net_camera.bind(style, epoch)):
		return
	set_camera_style(style)


func set_camera_style(style: String) -> void:
	camera_style = style
	for seat in seats:
		if seat.view:
			seat.view.camera.match_style = style


@rpc("authority", "call_remote", "reliable")
func net_cell(col: int, row: int, stage: int, crushed: bool, epoch: int = 0) -> void:
	if round_closed or epoch != online_round:
		return
	if _late(net_cell.bind(col, row, stage, crushed, epoch)):
		return
	world.set_stage(col, row, stage, crushed)


@rpc("authority", "call_remote", "reliable")
func net_fx(kind: String, at: Vector3, scale_: float, epoch: int = 0) -> void:
	if round_closed or epoch != online_round:
		return
	if _late(net_fx.bind(kind, at, scale_, epoch)):
		return
	fx.play(kind, at, scale_)
	var big := kind.begins_with("big:") or kind.begins_with("breakup:helicopter")
	if big or scale_ >= 1.5:
		_shake_near(Vector2(at.x, -at.z), 1.0 if big else 0.6)


@rpc("authority", "call_remote", "reliable")
func net_sfx(name_: String, at: Variant = null, visibility_at: Variant = null, epoch: int = 0) -> void:
	if round_closed or epoch != online_round:
		return
	if _late(net_sfx.bind(name_, at, visibility_at, epoch)):
		return
	if Audio.allows_position(visibility_at):
		audio.play(name_, at)


@rpc("authority", "call_remote", "reliable")
func net_round_end(winner: int, reason: String, epoch: int) -> void:
	if not round_closed and epoch == online_round and result < 0:
		_win_reason = reason
		_win(winner)


## Online host: the joining player's name arrives after the match has started.
func set_seat_name(slot: int, n: String) -> void:
	if slot < seats.size() and n.strip_edges() != "":
		seats[slot].name = n
		if seats[slot].view:
			seats[slot].view.set_player_name(n)


## Run `cb` after `sec` seconds of this node's time: the tween dies with the node (no callback into freed nodes
## after a match ends) and waits while the game is paused.
func _after(sec: float, cb: Callable) -> void:
	create_tween().tween_callback(cb).set_delay(sec)
