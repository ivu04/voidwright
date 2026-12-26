extends RefCounted
## A bare frame with every gun that turns, for tests and pictures.


static func make(computers := 1, pdcs := 2) -> Ship:
	var f := FrameYard.new()
	f.weld = 0.05
	for x: float in [0.62, -0.62]:
		f.bars([Vector3(x, 0, -8), Vector3(x, 0, -4), Vector3(x, 0, 0), Vector3(x, 0, 4), Vector3(x, 0, 8)])
	for z: float in [-7.9, -5.6, -4, 0, 2.4, 4, 7.9]:
		f.bar(Vector3(-0.52, 0, z), Vector3(0.52, 0, z))
	var core := f.put("core", Vector3(0, -0.5, 7.5))
	var reactors := [f.put("reactor", Vector3(0, -0.6, 4)), f.put("reactor", Vector3(0, -0.6, 2.4)), f.put("reactor", Vector3(0, -0.6, 0.3))]
	var seat := f.put("seat", Vector3(0, 0.8, 7.9))
	f.cable(seat, core)
	f.cable(core, reactors[0])
	f.cable(reactors[0], reactors[1])
	f.cable(reactors[1], reactors[2])
	for i in computers:
		f.cable(reactors[i], f.put("targeter", Vector3(0, -0.5, -4.0 - 3.9 * i)))
	var last: Part = core
	for i in pdcs:
		var p := f.mount("pdc" if i % 2 == 0 else "pdc_rail", Vector3(0.62 if i % 4 < 2 else -0.62, 0.1, 3.0 - 2.0 * i), Vector3.UP)
		f.cable(last, p)
		last = p
	return f.finish()
