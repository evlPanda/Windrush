extends RefCounted
## Local civil time and solar position. World X is east, Z is south.

const PATH := "user://windrush_time.cfg"
const UTC_OFFSET_SECONDS := 10 * 3600 # Queensland AEST, year-round.
# Island Bay borrows Gold Coast conditions. Real map coordinates are the
# launch positions converted from the surveyed EPSG:32756 grid to WGS84.
const LOCATIONS := [Vector2(-27.96, 153.41), Vector2(-27.957613, 153.413619), Vector2(-27.910776, 153.408868)]
const RATES := [0.0, 1.0, 30.0, 120.0]

var local_seconds := 0.0
var rate_index := 0
var preference_path := PATH


func _init() -> void:
	restore_defaults()


func restore_defaults() -> void:
	var today := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) + UTC_OFFSET_SECONDS)
	today.hour = 14
	today.minute = 0
	today.second = 0
	local_seconds = Time.get_unix_time_from_datetime_dict(today)
	rate_index = 0


func use_current_time() -> void:
	local_seconds = floorf((Time.get_unix_time_from_system() + UTC_OFFSET_SECONDS) / 60.0) * 60.0


func date() -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(int(local_seconds))


static func days_in_month(year: int, month: int) -> int:
	var days := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	return 29 if month == 2 and leap else days[month - 1]


func set_part(part: String, value: int) -> void:
	var civil := date()
	civil[part] = value
	civil.year = clampi(civil.year, 1900, 2100)
	civil.month = clampi(civil.month, 1, 12)
	civil.day = clampi(civil.day, 1, days_in_month(civil.year, civil.month))
	civil.hour = clampi(civil.hour, 0, 23)
	civil.minute = clampi(civil.minute, 0, 59)
	civil.second = 0
	local_seconds = Time.get_unix_time_from_datetime_dict(civil)


func set_minute_of_day(value: int) -> void:
	var civil := date()
	var minute_of_day := clampi(value, 0, 1439)
	civil.hour = floori(minute_of_day / 60.0)
	civil.minute = minute_of_day % 60
	civil.second = 0
	local_seconds = Time.get_unix_time_from_datetime_dict(civil)


func advance(delta: float) -> bool:
	if rate_index == 0:
		return false
	var previous_minute := floori(local_seconds / 60.0)
	local_seconds += delta * RATES[rate_index]
	if previous_minute == floori(local_seconds / 60.0):
		return false
	# Keep the selectable range valid, including when a fast clock reaches 2101.
	var end := Time.get_unix_time_from_datetime_string("2101-01-01T00:00:00")
	if local_seconds >= end:
		local_seconds = end - 60
		rate_index = 0
	return previous_minute != floori(local_seconds / 60.0)


func load_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(preference_path) != OK:
		return
	var saved: Variant = config.get_value("time", "local_seconds", local_seconds)
	if (saved is float or saved is int) and is_finite(float(saved)):
		var minimum := Time.get_unix_time_from_datetime_string("1900-01-01T00:00:00")
		var maximum := Time.get_unix_time_from_datetime_string("2100-12-31T23:59:00")
		local_seconds = clampf(float(saved), minimum, maximum)
	rate_index = clampi(int(config.get_value("time", "rate", rate_index)), 0, RATES.size() - 1)


func save_preferences() -> Error:
	var config := ConfigFile.new()
	config.set_value("time", "local_seconds", local_seconds)
	config.set_value("time", "rate", rate_index)
	return config.save(preference_path)


func sun_direction(location_index: int) -> Vector3:
	var coordinates: Vector2 = LOCATIONS[location_index]
	var direction := direction_at(local_seconds, coordinates.x, coordinates.y)
	if location_index > 0:
		# The surveyed maps use UTM zone 56 grid north (central meridian 153°E).
		var convergence := atan(tan(deg_to_rad(coordinates.y - 153.0)) * sin(deg_to_rad(coordinates.x)))
		direction = direction.rotated(Vector3.UP, convergence)
	return direction


static func direction_at(civil_seconds: float, latitude: float, longitude: float) -> Vector3:
	# US Naval Observatory approximate solar coordinates (J2000 epoch).
	# https://aa.usno.navy.mil/faq/sun_approx
	var days := (civil_seconds - UTC_OFFSET_SECONDS) / 86400.0 + 2440587.5 - 2451545.0
	var anomaly := deg_to_rad(fposmod(357.529 + 0.98560028 * days, 360.0))
	var mean_longitude := fposmod(280.459 + 0.98564736 * days, 360.0)
	var ecliptic := deg_to_rad(mean_longitude + 1.915 * sin(anomaly) + 0.020 * sin(2.0 * anomaly))
	var obliquity := deg_to_rad(23.439 - 0.00000036 * days)
	var right_ascension := atan2(cos(obliquity) * sin(ecliptic), cos(ecliptic))
	var declination := asin(sin(obliquity) * sin(ecliptic))
	var centuries := days / 36525.0
	var sidereal := fposmod(280.46061837 + 360.98564736629 * days + 0.000387933 * centuries * centuries, 360.0)
	var hour_angle := deg_to_rad(sidereal + longitude) - right_ascension
	var lat := deg_to_rad(latitude)
	var east := -cos(declination) * sin(hour_angle)
	var north := sin(declination) * cos(lat) - cos(declination) * cos(hour_angle) * sin(lat)
	var up := sin(declination) * sin(lat) + cos(declination) * cos(hour_angle) * cos(lat)
	var azimuth := atan2(east, north)
	var elevation := rad_to_deg(asin(clampf(up, -1.0, 1.0)))
	var apparent := deg_to_rad(elevation + _refraction(elevation))
	return Vector3(sin(azimuth) * cos(apparent), sin(apparent), -cos(azimuth) * cos(apparent)).normalized()


static func _refraction(elevation: float) -> float:
	# NOAA standard-atmosphere correction around the horizon.
	# https://gml.noaa.gov/grad/solcalc/calcdetails.html
	if elevation >= 85.0:
		return 0.0
	if elevation > 5.0:
		var t := tan(deg_to_rad(elevation))
		return (58.1 / t - 0.07 / pow(t, 3.0) + 0.000086 / pow(t, 5.0)) / 3600.0
	if elevation >= -0.575:
		return (1735.0 - 518.2 * elevation + 103.4 * elevation * elevation - 12.79 * pow(elevation, 3.0) + 0.711 * pow(elevation, 4.0)) / 3600.0
	if elevation > -5.0:
		return -20.774 / tan(deg_to_rad(elevation)) / 3600.0
	return 0.0
