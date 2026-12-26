extends RefCounted
## A bare frame with a seat and guns at its front, for tests and pictures.


static func make(types: Array) -> Ship:
	var f := FrameYard.new()
	f.weld = 0.05
	for x: float in [0.62, -0.62]:
		f.bars([Vector3(x, 0, -4), Vector3(x, 0, 0), Vector3(x, 0, 4)])
	for z: float in [0, 2.4, 3.9]:
		f.bar(Vector3(-0.52, 0, z), Vector3(0.52, 0, z))
	var half := maxf(types.size() * 0.5, 0.62) + 0.3
	f.bar(Vector3(-half, 0, -4.1), Vector3(half, 0, -4.1))
	var core := f.put("core", Vector3(0, -0.5, 3.9))
	var reactor := f.put("reactor", Vector3(0, -0.6, 2.4))
	var seat := f.put("seat", Vector3(0, 0.8, 0))
	f.cable(seat, core)
	f.cable(core, reactor)
	var last: Part = core
	for i in types.size():
		var p := f.mount(types[i], Vector3(i - (types.size() - 1) / 2.0, 0, -4.2), Vector3.FORWARD)
		f.cable(last, p)
		last = p
	return f.finish()
