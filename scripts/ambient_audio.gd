extends Node
## Two independent recorded wind layers over continuously synthesized water.

const Sailing = preload("res://scripts/sailing.gd")
const Settings = preload("res://scripts/control_settings.gd")
const SAMPLE_RATE := 22050.0
const MIXES := {
	"open_water": {"wind": 1.0, "water": 1.0, "soft": 0.42, "fizz": 0.24, "gust": 0.17},
	"onboard": {"wind": 1.40, "water": 0.95, "soft": 0.28, "fizz": 0.18, "gust": 0.28},
	"board_spray": {"wind": 0.40, "water": 1.35, "soft": 0.52, "fizz": 0.53, "gust": 0.12},
}

var settings := Settings.new()
var player := AudioStreamPlayer.new()
var playback: AudioStreamGeneratorPlayback
var random := RandomNumberGenerator.new()
var paused := false
var airflow := 0.0
var speed_ratio := 0.0
var planing := false
var airborne := false
var wind_pan := 0.0
var wind_gain := 0.0
var water_gain := 0.0
var soft_weight := 0.42
var soft_wind := PackedVector2Array()
var blowing_wind := PackedVector2Array()
var soft_position := 0.0
var blowing_position := 0.0
var soft_rate := 1.0
var blowing_rate := 1.0
var fizz := 0.24
var gust := 0.0
var gust_target := 0.0
var gust_wait := 0.0
var spray := 0.0
var spray_target := 0.0
var spray_wait := 0.0
var water_low := 0.0
var water_fast := 0.0
var water_filter := 0.24


func _ready() -> void:
	random.randomize()
	soft_wind = _load_wind("res://assets/audio/wind_soft_loop.wav")
	blowing_wind = _load_wind("res://assets/audio/wind_blowing_loop.wav")
	soft_position = random.randf_range(0.0, soft_wind.size() - 1.0)
	blowing_position = random.randf_range(0.0, blowing_wind.size() - 1.0)
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = SAMPLE_RATE
	stream.buffer_length = 0.35
	player.stream = stream
	add_child(player)
	if DisplayServer.get_name() != "headless":
		player.play()
		playback = player.get_stream_playback() as AudioStreamGeneratorPlayback
		advance_mix(1.0)
		_fill_buffer()


func update_state(state: Sailing) -> void:
	airflow = clampf(state.apparent_wind_speed / 34.0, 0.0, 1.0)
	speed_ratio = clampf(state.speed / 20.0, 0.0, 1.0)
	planing = state.planing
	airborne = state.airborne
	wind_pan = state.apparent_wind.dot(state.right()) / maxf(state.apparent_wind_speed, 1.0) * 0.24


func _process(delta: float) -> void:
	if paused or playback == null:
		return
	advance_mix(delta)
	_fill_buffer()


func advance_mix(delta: float) -> void:
	var mix: Dictionary = MIXES[settings.audio_style]
	# Independent, irregular envelopes avoid the rhythm of a periodic wind loop.
	gust_wait -= delta
	if gust_wait <= 0.0:
		gust_target = random.randf_range(-0.75, 1.0)
		gust_wait = random.randf_range(0.40, 3.20)
	spray_wait -= delta
	if spray_wait <= 0.0:
		spray_target = random.randf_range(-0.65, 1.0)
		spray_wait = random.randf_range(0.12, 0.85)
	gust = lerpf(gust, gust_target, 1.0 - exp(-delta * 1.5))
	spray = lerpf(spray, spray_target, 1.0 - exp(-delta * 7.0))
	var response := 1.0 - exp(-delta * 6.0)
	# Apparent airflow increases wind loudness from calm all the way to
	# roughly 66 knots of apparent wind, independently of board speed.
	var wind_target: float = 0.95 * pow(airflow, 1.10) * mix.wind * settings.audio_values.wind_volume
	wind_target *= 1.0 + gust * mix.gust * (0.35 + airflow * 0.65)
	var water_target: float = (lerpf(0.035, 0.21, speed_ratio) + (0.055 if planing else 0.0)) * mix.water * settings.audio_values.water_volume
	if airborne:
		water_target *= 0.15
	water_target *= 1.0 + spray * 0.12 * speed_ratio
	wind_gain = lerpf(wind_gain, wind_target, response)
	water_gain = lerpf(water_gain, water_target, response)
	# The narrow whistle becomes clearer at speed while the longer wind
	# recording remains underneath. Separate playback rates prevent sync.
	soft_weight = lerpf(soft_weight, mix.soft + airflow * 0.20, response)
	soft_rate = lerpf(soft_rate, lerpf(0.88, 1.14, airflow) * (1.0 + gust * 0.085), response)
	blowing_rate = lerpf(blowing_rate, lerpf(0.95, 1.08, airflow) * (1.0 - gust * 0.035), response)
	fizz = lerpf(fizz, mix.fizz * lerpf(0.70, 1.15, speed_ratio), response)
	water_filter = lerpf(water_filter, lerpf(0.17, 0.33, speed_ratio), response)


func _load_wind(path: String) -> PackedVector2Array:
	# The source recordings have already been trimmed, high-pass filtered
	# and crossfaded to seamless 16-bit stereo loops at our mix rate.
	# Load the imported resource so it is available inside exported PCK files.
	var stream := load(path) as AudioStreamWAV
	if stream == null or not stream.stereo or stream.format != AudioStreamWAV.FORMAT_16_BITS or stream.mix_rate != int(SAMPLE_RATE):
		push_error("Could not load wind recording: " + path)
		return PackedVector2Array([Vector2.ZERO])
	var pcm := stream.data
	var frames := PackedVector2Array()
	frames.resize(pcm.size() / 4)
	for i in range(frames.size()):
		var offset := i * 4
		frames[i] = Vector2(pcm.decode_s16(offset), pcm.decode_s16(offset + 2)) / 32768.0
	if frames.is_empty():
		push_error("Empty wind recording: " + path)
		return PackedVector2Array([Vector2.ZERO])
	return frames


func _loop_sample(frames: PackedVector2Array, position: float) -> Vector2:
	var index := floori(position)
	return frames[index].lerp(frames[(index + 1) % frames.size()], position - index)


func generate_frames(count: int) -> PackedVector2Array:
	var frames := PackedVector2Array()
	frames.resize(count)
	for i in range(count):
		var soft := _loop_sample(soft_wind, soft_position)
		var blowing := _loop_sample(blowing_wind, blowing_position)
		soft_position = fposmod(soft_position + soft_rate, float(soft_wind.size()))
		blowing_position = fposmod(blowing_position + blowing_rate, float(blowing_wind.size()))
		var wind := blowing.lerp(soft, soft_weight) * wind_gain
		# Preserve the original continuously synthesized water and spray.
		var water_noise := random.randf_range(-1.0, 1.0)
		water_low = lerpf(water_low, water_noise, 0.055)
		water_fast = lerpf(water_fast, water_noise, water_filter)
		var water_high := water_noise - water_fast
		var water := (water_low * 0.85 + (water_fast - water_low) * 0.70 + water_high * fizz) * water_gain
		var stereo := water_high * water_gain * 0.075
		frames[i] = Vector2(
			clampf(wind.x * (1.0 - wind_pan) + water + stereo, -0.9, 0.9),
			clampf(wind.y * (1.0 + wind_pan) + water - stereo, -0.9, 0.9))
	return frames


func _fill_buffer() -> void:
	var count := playback.get_frames_available()
	if count > 0:
		playback.push_buffer(generate_frames(count))


func pause(value: bool) -> void:
	paused = value
	player.stream_paused = value


func _exit_tree() -> void:
	if playback != null:
		player.stream_paused = false
		player.stop()
		playback = null
