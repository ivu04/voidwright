class_name Coat
extends RefCounted
## Paint. Every beam and plate has two sides that can be painted: the one its Y axis points
## out of, with the edges, and the one below. Part.coat is empty, or has [Color, finish] or
## null for each of the two. How the finishes look is in shaders/structure.gdshaderinc, in
## the same order; a new one needs a line in both.

const FINISHES := ["Panels", "Smooth", "Metallic", "Worn", "Hazard stripes", "Racing stripe", "Camouflage", "Hexagons"]
const COLORS := [Color("e9ebea"), Color("9a9fa3"), Color("4a4e54"), Color("17181b"), Color("c4161c"), Color("7a0f14"),
	Color("f0641e"), Color("f2b51d"), Color("f5e663"), Color("6fa83a"), Color("2f5d34"), Color("6b6a3c"),
	Color("35b7b0"), Color("5bb8ff"), Color("1f5fc4"), Color("14264f"), Color("7a4bb5"), Color("b99b6b")]
## What plates can be made of. Only the look changes. It goes for the whole piece, and paint goes
## on top. How they look is in dress() in shaders/structure.gdshaderinc, in the same order.
const MATERIALS := ["Standard plating", "Brushed steel", "Ceramic tiles", "Carbon composite", "Titanium"]
const FAR := [Color.WHITE, Color("a2a2a4"), Color("d6d0c4"), Color("33343a"), Color("9b948a")] # from far away, see FarShip
const PLATES := ["plate", "triangle", "armor"]
const NEVER := ["rock", "glass"]

## What is in the paint gun.
static var color := COLORS[4]
static var finish := 0
static var bare := false # it takes paint off instead
static var whole_ship := false
static var material := -1 # one of MATERIALS: the gun changes what plates are made of, and leaves the paint. -1: it paints


static func takes(part: Part) -> bool:
	return Parts.is_structure(part.type) and not part.type in NEVER


static func can_be_made_of(part: Part) -> bool:
	return part.type in PLATES


## Whether the gun, as it is set now, does anything to this part.
static func works_on(part: Part) -> bool:
	return takes(part) if material < 0 else can_be_made_of(part)


## What to say when it does not.
static func refusal() -> String:
	return "Paint only holds on beams and plates" if material < 0 else "Only plates, triangles and armor can change material"


## Makes a plate out of something else. Returns whether it was not that yet.
static func make_of(part: Part, what: int) -> bool:
	if not can_be_made_of(part) or part.plating == what:
		return false
	part.plating = what
	if part.node:
		show(part.node, part.coat, what)
	return true


## Which side of a part a normal in ship space belongs to.
static func side(part: Part, normal: Vector3) -> int:
	return 1 if part.type in Structure.SHEETS and part.xform.basis.y.dot(normal) < -0.5 else 0


## Paints one side of a part. `coat` is [Color, finish], or null for none. Returns whether
## it was not like that yet.
static func put(ship: Ship, part: Part, on: int, coat: Variant) -> bool:
	if not takes(part):
		return false
	var now: Array = part.coat.duplicate() if not part.coat.is_empty() else [null, null]
	if _same(now[on], coat):
		return false
	now[on] = coat
	part.coat = [] if now[0] == null and now[1] == null else now
	if ship and part.node:
		show(part.node, part.coat, part.plating)
	return true


static func _same(a: Variant, b: Variant) -> bool:
	return b == null if a == null else b != null and a[1] == b[1] and (a[0] as Color).is_equal_approx(b[0])


## What the gun would put on now.
static func loaded() -> Variant:
	return null if bare else [color, finish]


## One shot of the paint gun at a place on a ship. Returns how many sides changed.
static func spray(ship: Ship, part: Part, normal: Vector3) -> int:
	if ship is Fixed or not works_on(part):
		return 0
	var count := 0
	if material >= 0:
		for p: Part in ship.parts if whole_ship else [part]:
			count += int(make_of(p, material))
		return count
	if not whole_ship:
		return int(put(ship, part, side(part, normal), loaded()))
	# The outside of a ship is the side that looks away from its middle line. Inside stays as it is.
	for p in ship.parts:
		if takes(p) and (p.type in Structure.SHEETS) == (part.type in Structure.SHEETS):
			count += int(put(ship, p, outside(ship, p), loaded()))
	return count


static func outside(ship: Ship, part: Part) -> int:
	var out := part.center() - ship.center_of_mass
	out.z *= 0.3
	return side(part, out.normalized() if absf(out.normalized().dot(part.xform.basis.y)) > 0.5 else part.xform.basis.y * signf(out.dot(part.xform.basis.y)))


## Takes the paint of what is pointed at into the gun, or what it is made of.
static func pick_up(part: Part, normal: Vector3) -> bool:
	if material >= 0:
		if can_be_made_of(part):
			material = part.plating
		return can_be_made_of(part)
	if not takes(part) or part.coat.is_empty() or part.coat[side(part, normal)] == null:
		return false
	bare = false
	color = part.coat[side(part, normal)][0]
	finish = part.coat[side(part, normal)][1]
	return true


static func title() -> String:
	if material >= 0:
		return MATERIALS[material].to_lower()
	return "no paint" if bare else FINISHES[finish].to_lower()


static func show(node: GeometryInstance3D, coat: Array, plating := 0) -> void:
	node.set_instance_shader_parameter("plating", float(plating))
	node.set_instance_shader_parameter("coat_up", _value(coat, 0))
	node.set_instance_shader_parameter("coat_down", _value(coat, 1))


static func _value(coat: Array, on: int) -> Vector4:
	if coat.is_empty() or coat[on] == null:
		return Vector4.ZERO
	var c := (coat[on][0] as Color).srgb_to_linear()
	return Vector4(c.r, c.g, c.b, coat[on][1] + 1.0)


static func to_data(coat: Array) -> Array:
	return coat.map(func(c: Variant) -> Variant: return null if c == null else [c[0].to_html(false), c[1]])


## A material that is safe to use, whatever a file says.
static func plating_from(type: String, data: Variant) -> int:
	return clampi(int(data), 0, MATERIALS.size() - 1) if type in PLATES and (data is float or data is int) else 0


## Paint that is safe to use, whatever a file says.
static func from_data(data: Variant) -> Array:
	if not (data is Array and data.size() == 2):
		return []
	var out := []
	for c: Variant in data:
		if c is Array and c.size() == 2 and c[0] is String and Color.html_is_valid(c[0]) and (c[1] is float or c[1] is int):
			out.append([Color.html(c[0]), clampi(int(c[1]), 0, FINISHES.size() - 1)])
		else:
			out.append(null)
	return out if out[0] != null or out[1] != null else []
