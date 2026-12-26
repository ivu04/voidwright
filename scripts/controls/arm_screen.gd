class_name ArmScreen
extends Node3D
## The screen on the astronaut's left arm. The arm comes up, a panel rises on two rams,
## tips towards the face, slides its wings out and lights up. The mouse works on the glass.
## The whole arm is drawn at a small scale close to the eye, so that it never sticks in a wall.

signal closed
signal clicked
signal changed(part: Part)
signal asked_storage(from: Part) # an access port or a seat, to see all of the ship's storage

const SIZE := Vector2(1200, 627) # of the whole screen, in its own pixels
const TOP := 50.0 # of that, the row of tabs
const PAGE := Vector2(900, 470) # and of the page of one component, which lies in the lower right
const PAGE_AT := SIZE - PAGE
const GLASS := Vector2(0.45, 0.235) # in metres
const SHARP := 2.0 # screen pixels for each of its own
const RAISE := 0.18 # seconds for the arm
const UNFOLD := 0.45 # and for the panel
const QUICKER := 2.0 # when it goes away
const PLACE := Vector3(0, -0.18, -0.315) # of the arm, in front of the eye, while the screen comes out
const WIDE := 0.82 # of the window, how much the glass fills once it is held up to the face
const TALL := 0.8 # and at most this much of its height
const UNDER := 0.03 # of the window, left below the glass
const DEVICE := 0.62 # how big the panel is next to the model of it
const AXLE := Vector3(0, 0.081, -0.026) # where the panel turns on the arm, once it is up
const TIPPED := Basis(Vector3(1, 0, 0), Vector3(0, 0.99619, -0.08716), Vector3(0, 0.08716, 0.99619)) # 5 degrees back
const NEAR := 0.8 # scale
const LAYER := 2 # like the tools in hand, so the helmet lamp does not dazzle on it

var opened := false
var tab := "" # one of SuitPages.TABS
var part: Part # whose page is open, or null on the other tabs
var origin: Part # what was looked at when the screen came up, or null when it is only about you
var ship: Ship
var flight: Flight # to tell about the astronaut and the markers
var game: Survival # to tell what the station does
var page: ArmPages.Page
var time := 0.0 # how far it has come out, in seconds

var _bar: SuitPages.TopBar
var _frame: ShipPages.Frame # of the ship's tabs, if there is a ship
var _last: Part # the component to go back to
var _live := true
var _arm := Node3D.new()
var _bits := {} # name -> MeshInstance3D
var _view := SubViewport.new()
var _glass := MeshInstance3D.new()
var _paint := ShaderMaterial.new()
var _mouse := Vector2.INF


func _ready() -> void:
	process_priority = 100 # after the camera has moved
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	add_child(_arm)
	for name: String in ["fore", "hand_l", "upper"]:
		_bit(name, "astronaut", name)
	for name: String in ["arm_base", "arm_yoke", "arm_panel", "arm_wing_l", "arm_wing_r"]:
		_bit(name, "controls", name)
	for name: String in ["arm_ram", "arm_ram2"]:
		_bit(name, "controls", name)
		_bit(name + "_r", "controls", name)
	_view.size = Vector2i(SIZE * SHARP)
	_view.size_2d_override = Vector2i(SIZE)
	_view.size_2d_override_stretch = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.disable_3d = true
	add_child(_view)
	var shader := Shader.new()
	shader.code = "shader_type spatial;
		render_mode unshaded, shadows_disabled, fog_disabled;
		uniform sampler2D page : source_color, filter_linear;
		uniform float on = 0.0;
		void fragment() {
			// Opens from a bright line in the middle.
			float high = max(0.012, 1.0 - pow(1.0 - min(on * 1.6, 1.0), 3.0));
			if (on <= 0.0 || abs(UV.y - 0.5) * 2.0 > high) discard;
			vec3 c = texture(page, UV).rgb;
			c = mix(vec3(0.004, 0.006, 0.01), c, smoothstep(0.35, 1.0, on));
			c = mix(c, vec3(0.5, 0.75, 1.0), 0.75 * (1.0 - smoothstep(0.0, 0.8, on)));
			ALBEDO = c * 1.25;
		}"
	_paint.shader = shader
	_paint.set_shader_parameter("page", _view.get_texture())
	var quad := QuadMesh.new()
	quad.size = GLASS
	_glass.mesh = quad
	_glass.material_override = _paint
	_glass.layers = LAYER
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bits.arm_panel.add_child(_glass)
	_glass.position = Vector3(0, 0.045, 0.0341)
	# Its own light, so that it can be seen in a dark ship.
	for spot: Array in [[Vector3(-0.25, 0.45, 0.5), 0.55, Color(1.0, 0.95, 0.88)], [Vector3(0.5, 0.1, 0.4), 0.25, Color(0.7, 0.85, 1.0)]]:
		var light := OmniLight3D.new()
		light.position = spot[0]
		light.light_energy = spot[1]
		light.light_specular = 0.15 # no glare on the glass
		light.light_color = spot[2]
		light.omni_range = 1.5
		light.light_cull_mask = LAYER
		_arm.add_child(light)
	set_process(false)


func _bit(name: String, file: String, model: String) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Looks.mesh(file, model)
	m.layers = LAYER
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arm.add_child(m)
	_bits[name] = m


## Brings up a ship at the page of one of its components; of a hinge it is the fixed half.
## `live` if the ship is really there. Without a ship there are only the tabs about you.
func open(of: Part, on: Ship, live := true, at := "components") -> void:
	_drop_pages()
	origin = of
	ship = on
	_live = live
	_last = of
	if of:
		_frame = ShipPages.Frame.new(on, of, live, game)
		_frame.position.y = TOP
		_view.add_child(_frame)
		_frame.chose.connect(func(chosen: Part) -> void:
			clicked.emit()
			turn_to(chosen))
	_bar = SuitPages.TopBar.new((["components", "ship"] if of else []) + (["player", "gps", "radio"] if live else []))
	_view.add_child(_bar)
	_bar.closing.connect(close)
	_bar.chose.connect(func(chosen: String) -> void:
		clicked.emit()
		show_tab(chosen))
	show_tab(at)
	opened = true
	visible = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)
	_pose()


func show_tab(which: String) -> void:
	match which:
		"components": turn_to(_last if ship.parts.has(_last) else origin)
		"ship": turn_to(null)
		"player": _set_page(which, null, SuitPages.PlayerPage.new(flight))
		"gps": _set_page(which, null, SuitPages.GpsPage.new(flight))
		"radio": _set_page(which, null, RadioPage.new(flight))


## Shows the page of another component, or with null that of the whole ship.
func turn_to(of: Part) -> void:
	if of:
		_last = of
	_set_page("components" if of else "ship", of, ShipPages.page_for(of, ship, _live))
	_frame.show_part(of)


func _set_page(which: String, of: Part, next: ArmPages.Page) -> void:
	_let_go()
	_view.gui_release_focus()
	if page:
		page.queue_free()
	tab = which
	part = of
	page = next
	if page is ShipPages.InfoPage:
		page.origin = origin
		page.game = game
		page.flight = flight
		page.asked_storage.connect(func() -> void: asked_storage.emit(origin))
	if page is TargetPage:
		page.flight = flight
	var wide := page is SuitPages.WidePage
	page.position = Vector2(0, TOP) if wide else PAGE_AT
	_view.add_child(page)
	if _frame:
		_frame.visible = not wide
	_bar.show_tab(tab)
	page.clicked.connect(clicked.emit)
	page.changed.connect(func() -> void: changed.emit(part))


## A button may still be held on its preview.
func _let_go() -> void:
	if page is ArmPages.ButtonPage and is_instance_valid(ship):
		ship.hinges.press(part, false)


func _drop_pages() -> void:
	for node: Control in [page, _frame, _bar]:
		if node:
			node.queue_free()
	page = null
	_frame = null
	_bar = null


func close() -> void:
	if not opened:
		return
	opened = false
	_let_go()
	closed.emit()


## Away at once, without the animation.
func put_away() -> void:
	close()
	time = 0.0
	_end()


func _end() -> void:
	visible = false
	set_process(false)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_drop_pages()
	part = null
	origin = null
	_last = null
	ship = null


## Whether the glass is lit and can be used.
func ready_to_use() -> bool:
	return opened and time >= RAISE + UNFOLD * 0.8


func _process(delta: float) -> void:
	var gone := origin != null and (not is_instance_valid(ship) or not ship.parts.has(origin))
	if opened and gone:
		close()
	elif opened and part and not ship.parts.has(part): # it was destroyed
		turn_to(origin)
	time = clampf(time + (delta if opened else -delta * QUICKER), 0.0, RAISE + UNFOLD)
	if time <= 0.0 and not opened:
		_end()
		return
	if page and (gone or (part and not ship.parts.has(part))):
		_drop_pages()
	_pose()


## Where the arm is held up to the face: the glass fills the lower part of the window, whatever its shape.
func _close(camera: Camera3D) -> Vector3:
	var window := get_viewport().get_visible_rect().size
	var up := tan(deg_to_rad(camera.fov) / 2.0) # half of what can be seen, one metre away
	var glass := GLASS * DEVICE
	var away := maxf(glass.x / (2.0 * up * window.x / window.y * WIDE), glass.y / (2.0 * up * TALL))
	var middle := Vector3(0, up * away * (2.0 * UNDER - 1.0) + glass.y / 2.0, -away)
	return middle - Transform3D(TIPPED, AXLE) * (_glass.position * DEVICE)


## Everything where it belongs at this moment.
func _pose() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	global_transform = camera.global_transform.orthonormalized().scaled_local(Vector3.ONE * NEAR)
	var low := pow(1.0 - clampf(time / RAISE, 0.0, 1.0), 2.0) # the arm is still down
	var t := clampf((time - RAISE) / UNFOLD, 0.0, 1.0)
	_arm.transform = Transform3D(Basis(Vector3.BACK, -0.35 * low), PLACE.lerp(_close(camera), smoothstep(0.35, 1.0, t)) + Vector3(-0.08, -0.36, 0.05) * low)
	var tilt := smoothstep(0.0, 0.45, t)
	var wing := 1.0 - pow(1.0 - clampf((t - 0.45) / 0.35, 0.0, 1.0), 3.0)
	var elbow := Vector3(-0.17, -0.062, 0)
	var fore := Transform3D(Basis(Vector3.BACK, PI / 2.0) * Basis(Vector3.UP, PI), elbow)
	_bits.fore.transform = fore
	_bits.hand_l.transform = fore * Transform3D(Basis(), Vector3(0, -Astronaut.FOREARM, 0))
	var back := Vector3(-0.88, -0.47, 0.02).normalized()
	_bits.upper.transform = Transform3D(Basis(Quaternion(Vector3.DOWN, -back)), elbow + back * Astronaut.UPPER_ARM)
	var lift := 0.018 + 0.027 * tilt
	for side: String in ["", "_r"]:
		var x := 0.062 if side else -0.062
		_bits["arm_ram" + side].position = Vector3(x, 0.032 + 0.016 * tilt, -0.026)
		_bits["arm_ram2" + side].position = Vector3(x, 0.036 + lift, -0.026)
	var axle := Transform3D(Basis.from_scale(Vector3.ONE * DEVICE), Vector3(0, 0.036 + lift, -0.026))
	_bits.arm_yoke.transform = axle
	var panel := axle * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-90.0 * (1.0 - tilt) - 5.0 * tilt)), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, -0.115 * (1.0 - tilt), 0))
	_bits.arm_panel.transform = panel
	for side: Array in [["arm_wing_r", 1.0], ["arm_wing_l", -1.0]]:
		_bits[side[0]].transform = panel * Transform3D(Basis(), Vector3(-side[1] * 0.082 * (1.0 - wing), 0, 0.005 * clampf((t - 0.72) / 0.08, 0.0, 1.0)))
	_paint.set_shader_parameter("on", clampf((t - 0.8) / 0.2, 0.0, 1.0) if page else 0.0)


# --- The mouse and the keyboard ------------------------------------------------------------------------

## Takes an event of the game's window. While the screen is open, all of them are for it.
func handle(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			close()
		elif event.pressed and not event.echo and event.physical_keycode == KEY_G and ready_to_use() and _view.gui_get_focus_owner() == null:
			close()
		elif ready_to_use():
			_view.push_input(event, true)
		return
	if not event is InputEventMouse or not ready_to_use():
		return
	var at := on_glass(event.position)
	var copy: InputEventMouse = event.duplicate()
	copy.position = at
	if copy is InputEventMouseButton and copy.pressed: # a click elsewhere ends typing
		var field := _view.gui_get_focus_owner()
		if field is LineEdit and not field.get_global_rect().has_point(at):
			field.release_focus()
	copy.global_position = at
	if copy is InputEventMouseMotion:
		copy.relative = at - _mouse if _mouse.is_finite() else Vector2.ZERO
		_mouse = at
	_view.push_input(copy, true)


## Where on the page a place in the window is. Outside the page, it goes on past its edges.
func on_glass(place: Vector2) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	var to := _glass.global_transform.affine_inverse()
	var from := to * camera.project_ray_origin(place)
	var way := (to.basis * camera.project_ray_normal(place)).normalized()
	if absf(way.z) < 0.01:
		return Vector2(-1000, -1000)
	var hit := from - way * (from.z / way.z)
	return (Vector2(hit.x, -hit.y) / GLASS + Vector2(0.5, 0.5)) * SIZE


## Where in the window a place on the page of a component is. For tests.
func in_window(at: Vector2) -> Vector2:
	var p := ((at + PAGE_AT) / SIZE - Vector2(0.5, 0.5)) * GLASS
	return get_viewport().get_camera_3d().unproject_position(_glass.global_transform * Vector3(p.x, -p.y, 0))
