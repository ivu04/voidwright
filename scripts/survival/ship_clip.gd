class_name ShipClip
extends Node3D
## Creative mode: Ctrl + C, X and V for whole ships. A copy keeps the paint, the settings, the cargo and the
## fuel, and is whole again. What is pasted hangs in front of you as a hologram until a click puts it down.

const REACH := 3000.0 # metres to look for a ship
const STEP := 8.0 # milliseconds that may go into making a ship in one step
const SPARE := 6.0 # metres between you and the ship at first
const FURTHEST := 1000.0 # metres
const CHECKS := 150 # parts that are tried in one step
const LESS := 0.04 # metres that parts may reach into something
const FITS := Color(0.25, 0.7, 1.0, 0.35)
const BLOCKED := Color(1.0, 0.25, 0.2, 0.4)

var game: Survival
var saved := {} # what was copied, see Survival.pack()
var ship: Ship # what is being pasted. It is not in the world yet
var blocked := false

var _loading := {} # of the ship, until all of it is there
var _drawn := false # the hologram is there
var _far := 0.0 # metres from you to the middle of the ship
var _frame := Basis() # which way you looked when you pasted it
var _turn := Basis()
var _lift := Vector3.ZERO # what keeps it above the ground
var _next := 0 # the part to try next
var _hits := false # whether one was in the way since the first
var _clicked := false # the button that put it down is still held
var _box := AABB()
var _shell := MeshInstance3D.new() # only hides what is inside
var _ghost := MeshInstance3D.new()


func _init(of_game: Survival) -> void:
	game = of_game


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 50 # after the camera
	top_level = true
	for pass_number in 2:
		var node: MeshInstance3D = [_shell, _ghost][pass_number]
		var shader := Shader.new()
		shader.code = [
			"shader_type spatial;
			render_mode unshaded, depth_draw_always, shadows_disabled;
			void fragment() { ALBEDO = vec3(0.0); ALPHA = 0.0; }",
			"shader_type spatial;
			render_mode unshaded, depth_draw_never, shadows_disabled;
			uniform vec4 tint;
			void fragment() {
				float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.0);
				ALBEDO = tint.rgb * (0.9 + 0.4 * abs(NORMAL.y) + rim);
				ALPHA = clamp(tint.a + rim * 0.35, 0.0, 1.0);
			}"][pass_number]
		var paint := ShaderMaterial.new()
		paint.shader = shader
		paint.render_priority = pass_number
		node.material_override = paint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(ship) and not ship.is_inside_tree():
		ship.free()


# --- Keys -------------------------------------------------------------------------------------

## Whether it had a use for a key or a click.
func takes(event: InputEvent) -> bool:
	if not game.running or not game.creative:
		return false
	if event is InputEventKey and event.pressed:
		if event.ctrl_pressed and event.physical_keycode in [KEY_C, KEY_X, KEY_V]:
			if not event.echo:
				match event.physical_keycode:
					KEY_C: copy()
					KEY_X: cut()
					KEY_V: paste()
			return true
		if ship and not event.echo:
			match event.physical_keycode:
				KEY_R: turn(_frame.y, event.shift_pressed)
				KEY_T: turn(_frame.x, event.shift_pressed)
				KEY_Y: turn(_frame.z, event.shift_pressed)
				KEY_BACKSPACE: _turn = Basis()
				KEY_ESCAPE: cancel()
				_: return false
			return true
	elif event is InputEventMouseButton and event.pressed and ship:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_clicked = true
				place()
			MOUSE_BUTTON_RIGHT: cancel()
			MOUSE_BUTTON_WHEEL_UP: _far = minf(_far * 1.1, FURTHEST)
			MOUSE_BUTTON_WHEEL_DOWN: _far = maxf(_far / 1.1, 2.0)
			_: return false
		return true
	return false


## Whether the left button is for this, and not for the guns.
func has_mouse() -> bool:
	if _clicked and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_clicked = false
	return ship != null or _clicked


## For the line under the crosshair.
func status() -> String:
	if not _drawn:
		return "Getting %s ready" % saved.name
	return ("Something is in the way      " if blocked else "Left click  place it      ") + "Wheel  distance      R T Y  turn      Right click  cancel"


# --- Copying -----------------------------------------------------------------------------------

static func _can_take(what: Ship) -> bool:
	return not what is Fixed and not what.has_type("rock")


## The ship you look at, or else the one you sit in, or null.
func aimed() -> Ship:
	var flight := game.flight
	var a := flight.astronaut
	var own: Ship = a.seat_ship if a.seated() else null
	var eye := a.camera_transform() if own else Transform3D(a.head_basis(), a.eye())
	var hit := flight.first_hit(eye.origin, -eye.basis.z.normalized(), REACH, own.get_rid() if own else RID())
	return hit.ship if not hit.is_empty() and _can_take(hit.ship) else own


func copy() -> bool:
	var from := aimed()
	if from == null:
		game.message.emit("Look at a ship to copy it")
		return false
	_keep(from)
	game.message.emit("Copied %s. Ctrl + V to paste" % saved.name)
	return true


func _keep(from: Ship) -> void:
	saved = Survival.pack(from).duplicate(true)
	saved.name = SpeedMatch.name_of(game.flight, from)
	for entry: Dictionary in saved.ship:
		entry.erase("o") # nobody sits in a copy


func cut() -> bool:
	var flight := game.flight
	var a := flight.astronaut
	var from := aimed()
	var why := ""
	if from == null:
		why = "Look at a ship to cut it"
	elif a.seated() and from == a.seat_ship:
		why = "Get up first: you can't cut the ship you sit in"
	elif is_instance_valid(a.tools.hand.held) and a.tools.hand.held == from:
		why = "Let go of it first"
	var gone: Array[Ship] = []
	if why.is_empty():
		gone.append(from)
		for r: Array in flight.carriers.riders(from): # its own drones go along
			gone.append(r[0])
		if flight.docks.cluster(from).any(func(s: Ship) -> bool: return not s in gone):
			why = "Disconnect it from the other ship first"
		elif a.seated() and a.seat_ship in gone:
			why = "Get up first: you can't cut the ship you sit in"
	if why:
		game.message.emit(why)
		return false
	_keep(from)
	for wing in flight.carriers.out_from(from):
		if not wing.ship in gone and not (a.seated() and a.seat_ship == wing.ship):
			gone.append(wing.ship)
	for s in gone:
		flight.take_out(s)
	game.message.emit("Cut %s. Ctrl + V to paste" % saved.name)
	return true


# --- Pasting -----------------------------------------------------------------------------------

func paste() -> void:
	if saved.is_empty():
		game.message.emit("Nothing to paste. Look at a ship and press Ctrl + C first")
		return
	if ship:
		return
	game.flight.choose(game.flight.slot) # puts away a part that is in hand
	ship = Ship.new()
	_loading = ship.start_loading((saved.ship as Array).duplicate(true))
	_drawn = false
	_frame = game.spawner.facing()
	_turn = Basis()


func cancel() -> void:
	if ship:
		ship.free()
	_forget()


func _forget() -> void:
	ship = null
	_loading = {}
	_drawn = false
	visible = false
	_shell.mesh = null
	_ghost.mesh = null


func turn(axis: Vector3, fine: bool) -> void:
	_turn = (Basis(axis.normalized(), deg_to_rad(15.0 if fine else 90.0)) * _turn).orthonormalized()


## Where the ship would be.
func spot() -> Transform3D:
	var a := game.flight.astronaut
	var eye := a.camera_transform()
	var me := a.seat_ship.world_center() if a.seated() else a.global_position
	var turned := (_turn * _frame).orthonormalized()
	var middle := eye.origin - eye.basis.z.normalized() * (_far + eye.origin.distance_to(me))
	return Transform3D(turned, middle - turned * ship.center_of_mass + _lift)


func place() -> bool:
	if not _drawn:
		return false
	_find_ground()
	var at := spot()
	if not at.is_finite() or _in_the_way(at, 0, ship.parts.size()):
		blocked = true
		_tint()
		game.message.emit("Something is in the way")
		return false
	var made := ship
	_forget()
	game.spawner.put_down(made, saved.name, at)
	game.flight.sound.play_close("place", -5.0)
	return true


func _physics_process(_delta: float) -> void:
	if ship == null:
		return
	if not game.running or not game.creative:
		cancel()
		return
	if not _drawn:
		if not ship.go_on_loading(_loading, STEP):
			return
		if ship.parts.is_empty():
			game.message.emit("This ship can't be pasted")
			cancel()
			return
		Survival.fit_out(ship, saved.duplicate(true))
		_draw()
		return
	if Engine.get_physics_frames() % 6 == 0:
		_find_ground()
	_hits = _in_the_way(spot(), _next, _next + CHECKS) or _hits
	_next += CHECKS
	if _hits or _next >= ship.parts.size():
		blocked = _hits
		_tint()
		_next = 0
		_hits = false


func _process(_delta: float) -> void:
	visible = _drawn and not game.flight.busy
	if visible:
		global_transform = spot()


func _draw() -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	_box = AABB(ship.parts[0].center(), Vector3.ZERO)
	for part in ship.parts:
		_box = _box.merge(part.xform * part.bounds)
		var some := PackedVector3Array()
		var ways := PackedVector3Array()
		for solid in part.solids:
			solid.add_triangles(some, ways)
		points.append_array(part.xform * some)
		normals.append_array(Transform3D(part.xform.basis, Vector3.ZERO) * ways)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shell.mesh = mesh
	_ghost.mesh = mesh
	var a := game.flight.astronaut
	_far = ship.radius() + SPARE + (a.seat_ship.radius() if a.seated() else 0.0)
	_lift = Vector3.ZERO
	_next = 0
	_hits = false
	blocked = false
	_drawn = true
	_find_ground()
	_tint()


func _tint() -> void:
	(_ghost.material_override as ShaderMaterial).set_shader_parameter("tint", BLOCKED if blocked else FITS)


func _find_ground() -> void:
	_lift = Vector3.ZERO
	var at := spot()
	_lift = game.above_ground(ship, at).origin - at.origin


## Whether one of these parts would be inside something, or around you.
func _in_the_way(at: Transform3D, from: int, to: int) -> bool:
	var space := game.flight.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.margin = 0.0
	var box := BoxShape3D.new()
	query.shape = box
	box.size = _box.size
	query.transform = at * Transform3D(Basis(), _box.get_center())
	var a := game.flight.astronaut
	var person := not a.seated() and _box.grow(1.0).has_point(at.affine_inverse() * a.global_position)
	if not person and space.intersect_shape(query, 1).is_empty():
		return false # nothing near all of it
	var me := at.affine_inverse() * a.global_position
	for i in range(from, mini(to, ship.parts.size())):
		var part := ship.parts[i]
		if person and part.distance_to(me) < 0.6:
			return true
		for solid in part.solids:
			var b: AABB = solid.bounds
			box.size = (b.size - Vector3.ONE * LESS * 2.0).max(b.size * 0.5)
			query.transform = at * part.xform * Transform3D(Basis(), b.get_center())
			if not space.intersect_shape(query, 1).is_empty():
				return true
	return false
