class_name PushButton
extends RefCounted
## A button on a small hard point. A cable from the hard point leads to what it works.
## A button only ever says "on" or "off"; what is wired to it decides what that means.
## A new kind of button needs a line in Parts.DEFS, MOUNTS and MOUNT_ON, and in TYPES here.

const TYPES := ["button"]
const MODES := {
	"switch": ["Switch", "Press for on, press again for off"],
	"hold": ["Hold", "On only while you press it"],
	"hold_off": ["Hold for off", "Always on, off only while you press it"],
	"timer": ["Timer", "On for 5 s, then off by itself"],
}
const COLORS := [Color("ff5a3c"), Color("ff9f2e"), Color("ffc238"), Color("4fd27c"), Color("5bb8ff"), Color("b58cff"), Color("eef1f3")]
const DEFAULTS := {"mode": "switch", "text": "DOOR", "color": 0, "on": false, "does": "", "to": ""} # does: a command or OTHER, see Commands; "" works what is wired to it
const LONGEST := 8 # letters
const TIME := 5.0 # seconds that a timer stays on
const TRAVEL := 0.009 # how far the cap goes in
const LABEL := Vector2(0.098, 0.036) # room for the text

static var _paints := {}


static func clean(data: Variant) -> Dictionary:
	var out := DEFAULTS.duplicate()
	if data is Dictionary:
		if MODES.has(data.get("mode")):
			out.mode = data.mode
		if data.get("text") is String:
			out.text = data.text.left(LONGEST)
		if data.get("color") is float or data.get("color") is int:
			out.color = clampi(int(data.color), 0, COLORS.size() - 1)
		if Commands.is_command(str(data.get("does"))) or str(data.get("does")) == Commands.OTHER:
			out.does = data.does
		if data.get("to") is String:
			out.to = data.to.left(LONGEST)
		if data.get("on") is bool:
			out.on = data.on
	return out


static func is_on(part: Part) -> bool:
	if part.setup.does and Commands.kind(part.setup.does) != Commands.FLY:
		return part.live.get("lit", false) or part.live.get("down", false)
	match part.setup.mode:
		"switch": return part.setup.on
		"hold": return part.live.get("down", false)
		"hold_off": return not part.live.get("down", false)
	return part.live.get("left", 0.0) > 0.0


## The cap and its text, as they are now.
static func dress(part: Part) -> void:
	if part.node == null:
		return
	var cap: MeshInstance3D = part.node.get_node_or_null("cap")
	var label: Label3D
	if cap == null:
		cap = MeshInstance3D.new()
		cap.name = "cap"
		cap.mesh = Looks.mesh("controls", "button_cap")
		part.node.add_child(cap)
		label = Label3D.new()
		label.name = "text"
		label.font = UiLook.BOLD
		label.font_size = 96
		label.outline_size = 0
		label.double_sided = false
		label.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.0378)) # letters face +Z, buttons -Z
		cap.add_child(label)
	else:
		label = cap.get_node("text")
	cap.position = Vector3(0, 0, TRAVEL if part.live.get("down", false) else 0.0)
	cap.material_override = paint(part.setup.color, is_on(part))
	label.modulate = Color(0.02, 0.02, 0.025) if is_on(part) else Color(0.85, 0.87, 0.9)
	if label.text != part.setup.text:
		label.text = part.setup.text
		var size := UiLook.BOLD.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96)
		label.pixel_size = minf(LABEL.x / maxf(size.x, 1.0), LABEL.y / 70.0)


## Lit from inside when on, plain plastic of the same colour when off.
static func paint(color: int, on: bool) -> Material:
	var key := [color, on]
	if not _paints.has(key):
		var m := StandardMaterial3D.new()
		var c: Color = COLORS[color]
		m.albedo_color = c if on else c.darkened(0.45)
		m.roughness = 0.45
		if on:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 0.9
		_paints[key] = m
	return _paints[key]
