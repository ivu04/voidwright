class_name PlannerScreen
extends SurvivalScreen
## The station desk: the station from above, where its pieces are moved, turned, bought and sold.
## Inside, everything above the height of a door is cut away, so that you can reach what is in the rooms.

const CUT := 2.7 # metres over the floor where the view from the inside begins
const ALL := 200.0
const LOWEST := 22.0 # metres from the camera to the floor
const HIGHEST := 190.0
const FOV := 50.0
const MAGNET := 1.2 # metres from which edges of two pieces snap together
const GRID := 0.5
const FINE := 0.25 # and for what stands on something
const GOOD_TINT := Color(0.25, 1.0, 0.55, 0.42)
const BAD_TINT := Color(1.0, 0.2, 0.12, 0.45)
const HOVER_TINT := Color(1.0, 0.76, 0.22, 0.22)

var inside := false
var camera := Camera3D.new()
var hover: StationPiece
## What is on the mouse: {"kind", "piece": or null for a new one, "these": what comes along, "at": where the
## piece would go, "grab": from the mouse to the piece, "why": what is wrong there}
var held := {}

var _focus := Vector2(46, -14)
var _height := 122.0
var _mouse := Vector2.ZERO
var _on_map := false
var _ghost := Node3D.new()
var _tints := {} # colour -> material
var _wait := 0.0
var _lamp := DirectionalLight3D.new() # so that nothing lies in the dark
var _sheet := Control.new()
var _top := PanelContainer.new()
var _side := PanelContainer.new()
var _foot := PanelContainer.new()
var _list := VBoxContainer.new()
var _money := UiLook.label("", 22, Color.WHITE, true)
var _what := UiLook.label("", 19, Color.WHITE, true)
var _keys := UiLook.label("", 16, UiLook.DIM)
var _views: Array[Button] = []
var _shop := {} # kind -> Button


func _ready() -> void:
	camera.fov = FOV
	camera.far = 3000.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lamp.light_energy = 0.6
	_lamp.light_specular = 0.0
	camera.add_child(_lamp)
	_ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.gui_input.connect(_on_map_input)
	_sheet.mouse_exited.connect(func() -> void: _on_map = false)
	add_child(_sheet)
	for p: PanelContainer in [_top, _side, _foot]:
		p.theme = UiLook.theme()
		p.add_theme_stylebox_override("panel", UiLook.box(Color(UiLook.PANEL, 0.92), UiLook.LINE, 1, 14.0))
		add_child(p)
	_build()
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	_side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	_side.offset_top = 90
	_side.offset_bottom = -104
	_foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	_foot.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _build() -> void:
	var top := row(8)
	top.add_child(UiLook.label("Your station  ", 26, Color.WHITE, true))
	for text: String in ["Outside", "Inside"]:
		var b := button(text, look.bind(text == "Inside"))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(110, 40)
		_views.append(b)
		top.add_child(b)
	top.add_child(space())
	_money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_money)
	top.add_child(button("Close  (F)", close))
	_top.add_child(top)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.add_child(UiLook.label("Add a piece", 19, UiLook.ACCENT, true))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.x = 268
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_list)
	column.add_child(scroll)
	_side.add_child(column)
	for kind: String in StationPiece.KINDS:
		if StationPiece.KINDS[kind].has("price"):
			var b := button("", take_new.bind(kind))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_shop[kind] = b
			_list.add_child(b)
	var foot := VBoxContainer.new()
	foot.add_child(_what)
	foot.add_child(_keys)
	_foot.add_child(foot)


func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.station.add_child(camera)
	game.station.add_child(_ghost)
	_on_map = false
	_place_camera()
	camera.make_current()
	refresh()


func close() -> void:
	if not visible:
		return
	drop()
	_point_at(null)
	super()
	camera.current = false
	game.flight.astronaut._camera.make_current()
	for node: Node in [camera, _ghost]:
		if node.get_parent():
			node.get_parent().remove_child(node)


func _exit_tree() -> void:
	for node: Node in [camera, _ghost]:
		if node.get_parent() == null:
			node.queue_free()


func refresh() -> void:
	for i in 2:
		_views[i].set_pressed_no_signal((i == 1) == inside)
	_money.text = "Creative: everything is free     " if game.creative else "Money %s     " % Market.cash(game.money)
	for kind: String in _shop:
		var price := StationPiece.price(kind)
		_shop[kind].text = StationPiece.KINDS[kind].name if game.creative else "%s   %s" % [StationPiece.KINDS[kind].name, Market.cash(price)]
		_shop[kind].disabled = not game.creative and game.money < price
	_tell()


func look(from_inside: bool) -> void:
	inside = from_inside
	_point_at(null)
	_place_camera()
	refresh()


func cut() -> float:
	return CUT if inside else ALL


func _place_camera() -> void:
	camera.transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), Vector3(_focus.x, _height, _focus.y))
	_lamp.light_energy = 1.8 if inside else 0.6
	camera.near = maxf(_height - CUT, 0.5) if inside else 0.5


# --- Pieces on the mouse -------------------------------------------------------------------------

## Where the mouse points at some height, in the space of the station.
func spot_at(mouse: Vector2, height: float) -> Vector3:
	var from := game.station.to_local(camera.project_ray_origin(mouse))
	var way := game.station.global_basis.inverse() * camera.project_ray_normal(mouse)
	return from + way * ((height - from.y) / way.y)


func piece_at(mouse: Vector2) -> StationPiece:
	var from := game.station.to_local(camera.project_ray_origin(mouse))
	if inside:
		from = spot_at(mouse, CUT)
	var way := (game.station.global_basis.inverse() * camera.project_ray_normal(mouse)).normalized()
	var hit := game.station.pick(game.station.to_global(from), game.station.global_basis * way)
	var best: StationPiece = game.station.piece_of(hit.part) if hit else null
	var far: float = from.distance_to(hit.point) if hit else INF
	for one in game.station.pieces: # what has nothing to bump into
		if one.parts.is_empty() and one.box.position.y < cut():
			var p: Variant = one.box.intersects_ray(from, way)
			if p != null and from.distance_to(p) < far:
				far = from.distance_to(p)
				best = one
	return best


## Takes a piece that is there onto the mouse, with all that stands on it.
func take(one: StationPiece) -> bool:
	var these := game.station.group(one)
	var why := game.piece_stuck(these)
	if why:
		_say(why)
		return false
	_hold({"kind": one.kind, "piece": one, "these": these, "at": one.at, "grab": one.at.origin - spot_at(_mouse, one.at.origin.y)})
	for p in these:
		for bit: Array in p.bits:
			_ghost_of(bit[0], one.at.affine_inverse() * p.at * bit[1])
	return true


func take_new(kind: String) -> void:
	var none: Array[StationPiece] = []
	var plan := StationPiece.plan_at(kind, Transform3D())
	var at: Transform3D = held.at if held and held.kind == kind else Transform3D()
	_hold({"kind": kind, "piece": null, "these": none, "at": at, "grab": at.basis * -Vector3(plan.get_center().x, 0, plan.get_center().y)})
	for bit: Array in StationPiece.looks(kind):
		_ghost_of(bit[0], bit[1])


func _hold(what: Dictionary) -> void:
	drop()
	_point_at(null)
	held = what
	held["why"] = ""
	_wait = 0.0
	_ghost.visible = false
	_tell()


## Puts away what is on the mouse. A piece that was there already stays where it was.
func drop() -> void:
	held = {}
	for child in _ghost.get_children():
		_ghost.remove_child(child)
		child.queue_free()
	_tell()


func turn(by := 1) -> void:
	if held.is_empty():
		return
	var step := 90.0 if held.these.any(func(p: StationPiece) -> bool: return StationPiece.is_floor(p.kind)) or StationPiece.is_floor(held.kind) or StationPiece.KINDS[held.kind].has("works") else 45.0
	var spin := Basis(Vector3.UP, deg_to_rad(step * by))
	held.at = Transform3D((spin * held.at.basis).orthonormalized(), held.at.origin)
	held.grab = spin * held.grab
	_wait = 0.0


## Puts down what is on the mouse, if it fits there.
func put_down() -> bool:
	if held.is_empty():
		return false
	_aim()
	if held.why:
		_say(held.why)
		return false
	if held.piece:
		if not game.move_pieces(held.these, held.at * held.piece.at.affine_inverse()):
			return false
		drop()
	else:
		if not game.buy_piece(held.kind, held.at):
			return false
		if not game.creative and game.money < StationPiece.price(held.kind):
			drop() # or else there is another one on the mouse
		_wait = 0.0
	camera.make_current() # moving may have moved you
	game.flight.sound.play_close("place", -4.0)
	refresh()
	return true


## Sells what is on the mouse, or what it points at.
func sell() -> void:
	if held and held.piece == null:
		drop()
		return
	var one: StationPiece = held.piece if held else hover
	if one == null:
		return
	var why := game.sell_trouble(one)
	if why:
		_say(why)
		return
	drop()
	_point_at(null)
	game.sell_piece(one)
	game.flight.sound.play_close("remove", -4.0)
	refresh()


## Works out where the piece goes, and whether it can.
func _aim() -> void:
	var kind: String = held.kind
	var goal: Transform3D = held.at
	if StationPiece.is_floor(kind):
		goal.origin = spot_at(_mouse, 0.0) + held.grab
		goal.origin.y = 0.0
		goal.origin += _snap(kind, goal, held.these)
	else:
		var height := 0.0
		var top := NAN
		for again in 2: # the higher it stands, the more the view shifts
			var p: Vector3 = spot_at(_mouse, height) + held.grab
			goal.origin = Vector3(snappedf(p.x, FINE), 0.0, snappedf(p.z, FINE))
			top = game.station.top_at(goal.origin.x, goal.origin.z, cut(), held.these)
			height = 0.0 if is_nan(top) else top
		goal.origin.y = height + StationPiece.KINDS[kind].get("lift", 0.0)
		if is_nan(top):
			held.at = goal
			held.why = "It has to stand on something"
			return
	held.at = goal
	held.why = game.buy_trouble(kind, goal) if held.piece == null else game.move_trouble(held.these, goal * held.piece.at.affine_inverse())


## The shift that brings edges of a piece with a floor in line with those of its neighbours, or onto the grid.
func _snap(kind: String, at: Transform3D, but: Array[StationPiece]) -> Vector3:
	var mine := StationPiece.plan_at(kind, at)
	var best := Vector2(INF, INF)
	for one in game.station.pieces:
		if one in but or not StationPiece.is_floor(one.kind):
			continue
		var other := one.plan()
		if not mine.grow(MAGNET).intersects(other):
			continue
		for axis in 2:
			for d: float in [other.end[axis] - mine.position[axis], other.position[axis] - mine.end[axis], other.position[axis] - mine.position[axis], other.end[axis] - mine.end[axis]]:
				if absf(d) < MAGNET and absf(d) < absf(best[axis]):
					best[axis] = d
	for axis in 2:
		if is_inf(best[axis]):
			best[axis] = snappedf(mine.position[axis], GRID) - mine.position[axis]
	return Vector3(best.x, 0, best.y)


# --- Looks --------------------------------------------------------------------------------------

func _tint(color: Color) -> StandardMaterial3D:
	if not _tints.has(color):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = color
		m.no_depth_test = color != HOVER_TINT # seen through a roof as well
		_tints[color] = m
	return _tints[color]


func _ghost_of(name: String, at: Transform3D) -> void:
	if StationPiece.is_leg(name):
		return
	var node := MeshInstance3D.new()
	node.mesh = Station.piece(name)
	node.transform = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(node)


func _point_at(one: StationPiece) -> void:
	if one == hover:
		return
	for p: StationPiece in [hover, one]:
		if p:
			for node in p.nodes:
				if node is MeshInstance3D:
					node.material_overlay = _tint(HOVER_TINT) if p == one else null
	hover = one
	_tell()


func _say(text: String) -> void:
	_what.text = text
	_what.add_theme_color_override("font_color", UiLook.WARN)


func _tell() -> void:
	_what.add_theme_color_override("font_color", Color.WHITE)
	var one: StationPiece = held.piece if held else hover
	var back := ""
	if one and StationPiece.price(one.kind) and not game.creative:
		back = " for %s" % Market.cash(int(StationPiece.price(one.kind) * StationPiece.BACK))
	if held:
		_what.text = StationPiece.KINDS[held.kind].name
		_keys.text = "Left click  put it down      R  turn      Right click  cancel" + ("      X  sell it%s" % back if one and StationPiece.price(one.kind) else "")
	elif one:
		_what.text = one.info("name")
		_keys.text = "Left click  pick it up" + ("      X  sell it%s" % back if StationPiece.price(one.kind) else "")
	else:
		_what.text = "Click a piece to move it, or add one from the list"
		_keys.text = "W A S D or drag with the right button  move the view      Wheel  zoom      V  inside or outside      F  close"


func _process(delta: float) -> void:
	if not visible or not is_instance_valid(game.station):
		return
	var way := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if way:
		_pan(way * _height * 0.7 * delta)
	if held.is_empty():
		return
	_ghost.visible = _on_map
	_wait -= delta
	if _on_map and _wait <= 0.0:
		_wait = 0.05
		var before: String = held.why
		_aim()
		_ghost.transform = held.at
		for node: MeshInstance3D in _ghost.get_children():
			node.material_override = _tint(BAD_TINT if held.why else GOOD_TINT)
		if held.why != before:
			if held.why:
				_say(held.why)
			else:
				_tell()


func _pan(by: Vector2) -> void:
	_focus = (_focus + by).clamp(Vector2(-90, -160), Vector2(210, 130))
	_place_camera()


func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position
		_on_map = true
	if event is InputEventMouseMotion:
		if event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			_pan(-event.relative * 2.0 * _height * tan(deg_to_rad(FOV) / 2.0) / _sheet.size.y)
		elif held.is_empty():
			_point_at(piece_at(_mouse))
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if held:
					put_down()
				else:
					var one := piece_at(_mouse)
					if one:
						click()
						take(one)
			MOUSE_BUTTON_RIGHT:
				if held:
					click()
					drop()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var under := spot_at(_mouse, 0.0)
				_height = clampf(_height * (0.87 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.15), LOWEST, HIGHEST)
				_place_camera()
				var now := spot_at(_mouse, 0.0) # what is under the mouse stays there
				_pan(Vector2(under.x - now.x, under.z - now.z))


## Before the rest of the game sees the keys.
func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			if held.is_empty() or event.echo:
				return
			drop()
		KEY_R:
			if not event.echo:
				turn(-1 if event.shift_pressed else 1)
		KEY_X, KEY_DELETE:
			if not event.echo:
				sell()
		KEY_V:
			if not event.echo:
				look(not inside)
		KEY_W, KEY_A, KEY_S, KEY_D: pass
		_: return
	get_viewport().set_input_as_handled()
