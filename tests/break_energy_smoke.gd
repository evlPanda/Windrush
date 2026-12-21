extends SceneTree

const Water = preload("res://scripts/water_surface.gd")
const Swell = preload("res://scripts/swell_settings.gd")
const Bathymetry = preload("res://scripts/bathymetry.gd")
const Landscape = preload("res://scripts/bay_landscape.gd")
const Breakers = preload("res://scripts/wave_breakers.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	print("PASS " if condition else "FAIL ", message)
	if not condition:
		failures += 1


func run() -> void:
	var settings := Swell.default_values()
	settings.swell_height = 2.4
	settings.swell_length = 40.0
	Water.rebuild(settings)
	var field := Water.break_energy
	var crest := Vector2(500, 500)
	var highest := -INF
	for step in range(80):
		var at := Vector2(500, 500) + Water.nominal_swell_velocity.normalized() * step
		var raw := Water.raw_swell_height(at, 0.0)
		if raw > highest:
			crest = at
			highest = raw
	crest = Water.nearby_crest(crest, 0.0)
	var travel := Water.local_swell_velocity(crest)
	var wavelength := Water.local_swell_wavelength(crest)
	var no_land := func(_at: Vector2): return false
	field.begin_update(crest, 0.0, travel, Water.local_swell_velocity, no_land)
	field.record(crest, travel, wavelength, 10.0, 0.90)
	field.publish()
	check(not field.active and field.sample(crest, 0.0) == 0.0, "new breaker starts with its original crest energy")
	field.begin_update(crest, 0.8, travel, Water.local_swell_velocity, no_land)
	field.publish()
	var moved := crest + travel * 0.8
	var loss := field.sample(moved, 0.8)
	check(loss > 0.85 and field.active, "completed breaker dissipates about ninety percent of its energy")
	var unbroken := Water._unbroken_swell(moved, 0.8, Water.seabed.sample(moved))
	var physical := Water.raw_swell_height(moved, 0.8)
	check(absf(unbroken) > 0.10 and absf(physical - unbroken * sqrt(1.0 - loss)) < 0.0001, "actual swell height follows the square root of remaining energy")
	check(field.sample(moved - travel.normalized() * wavelength, 0.8) < 0.01, "the next crest retains its own energy")
	check(is_equal_approx(loss, field.sample(moved + travel * 0.05, 0.85)), "spent crest advances continuously between field updates")
	field.begin_update(moved, 3.0, travel, Water.local_swell_velocity, no_land)
	field.publish()
	check(field.sample(crest + travel * 3.0, 3.0) > 0.85, "a spent wave cannot regain its energy after the breaking event ends")
	field.clear()
	check(not field.active and field.patches.is_empty(), "reset clears the old wave history")

	var landscape := Landscape.new()
	root.add_child(landscape)
	var effect := Breakers.new()
	effect.curl_material = landscape.ocean_material
	root.add_child(effect)
	effect.random.seed = 911
	var shared := false
	var max_loss := 0.0
	for i in range(300):
		var time := float(i) / 60.0
		effect.update_breakers(Bathymetry.REEF_CENTER, Vector2.UP, time, 1.0 / 60.0, 1.0, landscape.hits_land, 1.0, landscape.shore_sample)
		landscape.refresh_barrels(time)
		if field.active:
			shared = shared or (landscape.ocean_material.get_shader_parameter("break_energy_field") == field.texture and effect.material.get_shader_parameter("break_energy_field") == field.texture)
			for patch in field.patches:
				max_loss = maxf(max_loss, field.sample(patch.at, time))
	check(max_loss > 0.65, "real breaking reef crests generate persistent energy loss")
	check(shared, "ocean, curling lip and spilling foam share the gameplay energy field")
	settings.break_energy_loss = 0.0
	Water.rebuild(settings)
	effect.reset()
	for i in range(120):
		effect.update_breakers(Bathymetry.REEF_CENTER, Vector2.UP, float(i) / 60.0, 1.0 / 60.0, 1.0, landscape.hits_land, 1.0, landscape.shore_sample)
	check(not field.active and field.patches.is_empty(), "zero energy loss disables the collapse damping")
	effect.queue_free()
	landscape.free()
	await process_frame
	print("BREAK ENERGY SMOKE RESULT: ", failures, " failures")
	quit(failures)
