class_name Ore
extends RefCounted
## What an asteroid holds: veins of ore, each a warped ball at a place inside the rock.
## The same sum is done in shaders/structure.gdshaderinc, so what you see is what you get.

const KINDS := ["ore_iron", "ore_copper", "ore_ice", "ore_uranium", "ore_silicon", "ore_salt", "ore_nickel", "ore_titanium", "ore_gold", "ore_platinum"]
const SHARE := [0.24, 0.14, 0.14, 0.05, 0.12, 0.07, 0.10, 0.07, 0.04, 0.03] # how common each one is in the test range
const VEINS := 12 # room for this many in the shader
const KG := 64.0 # kilograms in a cubic metre of vein: one for each voxel burned

var veins := PackedVector4Array() # place and radius
var kinds := PackedInt32Array()
var _name := 0
var _paint: ShaderMaterial


## `rich` makes the veins wider.
static func make(size: float, seed_value: int, share := SHARE, rich := 1.0) -> Ore:
	var o := Ore.new()
	o._name = seed_value
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value * 7919 + 13
	# An asteroid is mostly one thing, with some of another.
	var main := dice.rand_weighted(share)
	var other := dice.rand_weighted(share)
	for i in VEINS:
		var way := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
		var deep := dice.randf_range(0.62, 1.0) if i < 8 else dice.randf_range(0.15, 0.6) # most of them show at the surface
		var at := way * size * deep
		o.veins.append(Vector4(at.x, at.y, at.z, size * dice.randf_range(0.17, 0.32) * rich))
		o.kinds.append(main if dice.randf() < 0.7 else other)
	return o


## Nothing but one kind, for pieces that have come loose.
static func solid(kind: int) -> Ore:
	var o := Ore.new()
	o._name = -1 - kind
	o.veins.resize(VEINS)
	o.veins[0] = Vector4(0, 0, 0, 100)
	o.kinds.resize(VEINS)
	o.kinds.fill(kind)
	return o


## For plain rock.
static func nothing() -> Ore:
	var o := Ore.new()
	o.veins.resize(VEINS)
	o.veins.fill(Vector4(0, 0, 0, 0.001))
	o.kinds.resize(VEINS)
	return o


## The kind of ore at a point in the part, or -1 for plain rock.
func at(p: Vector3) -> int:
	var warp := sin(p.x * 4.1 + p.y * 1.7) * sin(p.y * 3.3 - p.z * 2.1) * sin(p.z * 3.7 + p.x * 1.3) * 0.35
	var best := 1.0
	var kind := -1
	for i in veins.size():
		var v := veins[i]
		var d := p.distance_to(Vector3(v.x, v.y, v.z)) / v.w + warp
		if d < best:
			best = d
			kind = kinds[i]
	return kind


func material() -> ShaderMaterial:
	if _paint == null:
		_paint = Parts.structure_material("rock", _name)
		_paint.set_shader_parameter("veins", veins)
		_paint.set_shader_parameter("vein_kinds", kinds)
	return _paint


## Adds to a tally of what came loose: kind -> [kilograms, sum of places by weight].
static func tally(found: Dictionary, kind: int, kg: float, at_point: Vector3) -> void:
	if not found.has(kind):
		found[kind] = [0.0, Vector3.ZERO]
	found[kind][0] += kg
	found[kind][1] += at_point * kg
