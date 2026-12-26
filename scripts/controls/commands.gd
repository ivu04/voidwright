class_name Commands
extends RefCounted
## What a button can do besides working what is wired to it: fly the ship, and give the orders
## that otherwise have a key. The button needs a way to a flight computer: a panel on the seat,
## or a cable. A new command needs a line in ALL, and an answer in order(), or in Flight if it
## is not about the ship alone.

const FLY := 0 # goes on for as long as the button is on
const ONCE := 1 # happens when it is pressed
## key: [what it says on the button, name, kind, push in the directions of the seat, turn]
const ALL := {
	"forward": ["FWD", "Forward", FLY, Vector3.FORWARD, Vector3.ZERO],
	"back": ["BACK", "Backward", FLY, Vector3.BACK, Vector3.ZERO],
	"left": ["LEFT", "Left", FLY, Vector3.LEFT, Vector3.ZERO],
	"right": ["RIGHT", "Right", FLY, Vector3.RIGHT, Vector3.ZERO],
	"up": ["UP", "Up", FLY, Vector3.UP, Vector3.ZERO],
	"down": ["DOWN", "Down", FLY, Vector3.DOWN, Vector3.ZERO],
	"nose_up": ["NOSE UP", "Nose up", FLY, Vector3.ZERO, Vector3.RIGHT],
	"nose_down": ["NOSE DN", "Nose down", FLY, Vector3.ZERO, Vector3.LEFT],
	"turn_left": ["TURN L", "Turn left", FLY, Vector3.ZERO, Vector3.UP],
	"turn_right": ["TURN R", "Turn right", FLY, Vector3.ZERO, Vector3.DOWN],
	"roll_left": ["ROLL L", "Roll left", FLY, Vector3.ZERO, Vector3.BACK],
	"roll_right": ["ROLL R", "Roll right", FLY, Vector3.ZERO, Vector3.FORWARD],
	"fire": ["FIRE", "Fire the gun", FLY, Vector3.ZERO, Vector3.ZERO],
	"gun": ["GUN", "Next gun", ONCE],
	"faster": ["THR +", "Throttle +10%", ONCE],
	"slower": ["THR -", "Throttle -10%", ONCE],
	"full": ["FULL", "Full throttle", ONCE],
	"cut": ["CUT", "Throttle off", ONCE],
	"dampers": ["DAMP", "Dampers", ONCE],
	"dock": ["DOCK", "Connector", ONCE],
	"drones": ["DRONES", "Drones", ONCE],
	"lights": ["LIGHTS", "All lights", ONCE],
	"storage": ["CARGO", "Storage", ONCE],
	"arm": ["SHIP", "Ship screen", ONCE],
	"radio": ["RADIO", "Radio", ONCE],
}
const OTHER := "button" # presses the buttons with a certain name
const TURN := 0.6 # of the full stick


static func is_command(does: String) -> bool:
	return ALL.has(does)


static func kind(does: String) -> int:
	return ALL[does][2] if ALL.has(does) else -1


## What a button on a ship does, in words.
static func title(setup: Dictionary) -> String:
	if setup.does == OTHER:
		return "Presses %s" % setup.to
	return ALL[setup.does][1] if ALL.has(setup.does) else "What is wired to it"


## Whether the lamp of a button that gives an order once is lit, because what it is about is on.
static func lit(ship: Ship, does: String) -> bool:
	match does:
		"dampers": return ship.dampers
		"full": return ship.cruise >= 0.99
		"dock": return ship.led or not ship.train.is_empty()
		"lights": return ship.lights.all.any(ship.lights.is_lit)
	return false


## Does what is only about the ship. Returns false if somebody else has to.
static func order(ship: Ship, does: String) -> bool:
	match does:
		"faster": ship.cruise = clampf(snappedf(ship.cruise + 0.1, 0.1), 0.0, 1.0)
		"slower": ship.cruise = clampf(snappedf(ship.cruise - 0.1, 0.1), 0.0, 1.0)
		"full": ship.cruise = 1.0
		"cut": ship.cruise = 0.0
		"dampers": ship.dampers = not ship.dampers
		"gun":
			var guns := Flight.guns_of(ship)
			if not guns.is_empty():
				ship.weapon = guns[(guns.find(ship.weapon) + 1) % guns.size()]
		"lights": ship.lights.toggle_all()
		_: return false
	return true


## What the buttons that are on add to the controls: [push, turn, whether to fire], in the
## space of the ship. Left and right are those of the seat.
static func pushes(ship: Ship, buttons: Array[Part]) -> Array:
	var push := Vector3.ZERO
	var turn := Vector3.ZERO
	var fire := false
	for button in buttons:
		var does: String = button.setup.does
		if kind(does) != FLY or not PushButton.is_on(button) or not ship.linked(button):
			continue
		push += ALL[does][3]
		turn += ALL[does][4]
		fire = fire or does == "fire"
	if push == Vector3.ZERO and turn == Vector3.ZERO:
		return [push, turn, fire]
	var facing := Basis()
	for part in ship.parts:
		if part.type == "seat" and ship.linked(part):
			facing = part.xform.basis
			break
	return [Flight._tidy(facing * push.clampf(-1.0, 1.0)), Flight._tidy(facing * turn.clampf(-1.0, 1.0) * TURN), fire]
