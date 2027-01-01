## Configure → Info in the headset: what every vehicle, enemy and map object in the game does. The facts follow the
## game's rules (`Vehicle`, `Projectiles`, `MapWorld`, `Turrets`, `Troops`, `Hazards`, `Game`).
extends RefCounted

const SECTIONS := [
	["Vehicles (yours and the enemy's)", [
		["Jeep", "Fast but very fragile, with no radar. Lobs grenades at nearby targets. The only vehicle that can carry a flag. Left trigger inflates floats on water; they cannot be stowed over deep water."],
		["Tank", "Slow and well armoured. Its turret turns independently. Right trigger fires shells at ground targets, left trigger anti-air."],
		["Helicopter", "Fastest vehicle and flies over obstacles. B or Y switches shells and missiles; right trigger fires at the ground, left at air targets. Depots cannot refill it."],
		["ASV", "Slowest, with the strongest armour. Fires missiles straight ahead, three then a reload (right trigger ground, left anti-air). B or Y lays a mine. Deep water sinks it."],
		["Fuel, damage and wrecks", "A vehicle that runs out of fuel is destroyed. Deep water sinks ground vehicles, except a jeep on floats. Wrecks block movement and shots for a while. Each map limits your vehicle stock; losing all of it loses the match."],
	]],
	["Enemies and hazards", [
		["Gun turrets", "Small and large gun towers track the other side's vehicles and fire missiles. Damage stops them firing; more damage leaves ruins. Their missiles can also damage buildings."],
		["Foot soldiers", "Run out when certain buildings are damaged. They flee vehicles and sometimes throw grenades back. Enemy fire, mine blasts or the touch of a vehicle kills them."],
		["Gun drone", "On maps with drones, one may come after a vehicle that stays in the same spot for about six seconds with few enemy turrets watching. It strafes with its gun; one solid hit downs it."],
		["Submarine", "Surfaces if a ground vehicle stays beyond the map edge, or a helicopter stays over open deep sea too long. Its homing missile destroys what it hits."],
		["Mines", "Some maps have neutral field mines; ASVs lay more, up to 30 per team in a match. Once armed, a mine can catch your own vehicles too. Blasts damage nearby objects and can set off other mines. A helicopter in flight does not trigger them. During a ceasefire, team mines spare the other side."],
	]],
	["Flags, base and supplies", [
		["Flag", "Take the exposed enemy flag with a jeep and drive it onto your bunker pad to win. It drops if the jeep is destroyed, or when you press B or Y. A jeep can also pick up and move your own flag."],
		["Flag house", "One of a side's flag houses hides its flag; the rest are decoys. Damage can reveal the flag, though it may first slip to another intact house. Destroy the house it shows in before taking it."],
		["Bunker", "Your base: vehicles rise from it on a lift. Stop on your pad and press a trigger to go back and choose another vehicle."],
		["Fuel depot", "Stop a jeep, tank or ASV on its striped pad to refuel. Either side can use it. Weapons easily destroy it."],
		["Ammo depot", "Stop a jeep, tank or ASV on its pad to reload weapons. It does not supply ASV mines."],
	]],
	["Buildings", [
		["Houses and factories", "Destructible buildings. Damaging one can send soldiers out; a strong enough hit may destroy it before anyone escapes."],
		["Barracks", "Bunker-like buildings that can release a larger group of soldiers when damaged."],
		["Hospital", "Can release a large group of soldiers when damaged. It does not repair vehicles."],
		["Outpost", "A small fortified building that can release soldiers when damaged."],
		["Prison", "When damaged, releases soldiers who fight for the side opposite the prison's owner."],
		["Watchtower", "An unarmed wooden tower. It can be destroyed."],
		["Tent", "One hit, or a ground vehicle driving into it at speed, flattens it."],
	]],
	["Barriers and scenery", [
		["Walls", "Block ground vehicles but can be shot down. Missiles break them faster than shells."],
		["Gates", "Open for their own side and block the other. They can be destroyed, including by a neighbouring wall or tower collapsing."],
		["Bridges", "Carry vehicles over water. Enough hits destroy a section, leaving the water below."],
		["Palms and trees", "Block ground vehicles. One hit destroys them."],
		["Bushes and planters", "Block ground vehicles, but a fast tank or ASV flattens them. One hit destroys them."],
		["Rocks", "Stop the jeep; tanks and ASVs can drive over them. They cannot be destroyed."],
	]],
]


static func build(into: VBoxContainer) -> void:
	for section: Array in SECTIONS:
		var heading: String = section[0]
		for item: Array in section[1]:
			var entry := Entry.new()
			var words := VBoxContainer.new()
			words.mouse_filter = Control.MOUSE_FILTER_IGNORE
			entry.add_child(words)
			# Inside the first entry, so scrolling back to it brings the heading with it.
			if heading != "":
				words.add_child(MenuParts.caption(heading, 20))
				heading = ""
			words.add_child(MenuParts.line(item[0], 20, Kit.AMBER_SOFT))
			var body := Kit.text(item[1], 18, Kit.TEXT)
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			words.add_child(body)
			into.add_child(entry)


## One description. It takes the focus so the stick can walk the list (the scroll follows) and shows where it is.
class Entry:
	extends PanelContainer

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_PASS  # the scroll wheel goes on to the list
		var s := StyleBoxEmpty.new()
		s.set_content_margin_all(8)
		add_theme_stylebox_override("panel", s)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		if has_focus():
			draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2.0), Kit.GLOW, false, 2.0)
