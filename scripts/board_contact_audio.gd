extends Node
## Original short board-on-water impacts, spaced by travel through rough water.

const Sailing = preload("res://scripts/sailing.gd")
const Water = preload("res://scripts/water_surface.gd")
const SAMPLE_RATE := 22050

var samples: Array[AudioStreamWAV] = []
var voices: Array[AudioStreamPlayer] = []
var random := RandomNumberGenerator.new()
var distance := 0.0
var next_contact := 1.0
var voice_index := 0
var volume_multiplier := 1.0


func _ready() -> void:
	random.randomize()
	var synthesis := RandomNumberGenerator.new()
	synthesis.seed = 73162
	for i in range(6):
		samples.append(_make_impact(synthesis))
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)


func _make_impact(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration := rng.randf_range(0.07, 0.115)
	var count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var resonance := rng.randf_range(180.0, 310.0)
	var low_noise := 0.0
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low_noise = lerpf(low_noise, noise, 0.23)
		var crack := (noise - low_noise) * 0.62 * exp(-t * 108.0)
		var knock := sin(TAU * resonance * t) * 0.26 * exp(-t * 65.0)
		knock += sin(TAU * resonance * 2.15 * t) * 0.09 * exp(-t * 88.0)
		var splash := low_noise * 0.36 * exp(-t * 43.0)
		var envelope := smoothstep(0.0, 0.001, t) * (1.0 - smoothstep(duration - 0.012, duration, t))
		var sample := clampf((crack + knock + splash) * envelope, -1.0, 1.0)
		data.encode_s16(i * 2, roundi(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = data
	return stream


func update_contact(state: Sailing, time: float, delta: float) -> float:
	if state.landing_impact > 0.0:
		distance = 0.0
		_play_impact(maxf(0.5, state.landing_impact))
		return state.landing_impact
	if state.airborne or not state.planing or state.wipeout_time > 0.0:
		distance = 0.0
		return 0.0
	# Sample the relative water motion at the nose, looking slightly ahead
	# and behind in time along the board's actual trajectory.
	var velocity := state.forward() * state.speed
	var bow := state.position + state.forward() * 0.85
	var interval := 0.06
	var center := Water.height(bow, time)
	var ahead := Water.height(bow + velocity * interval, time + interval)
	var behind := Water.height(bow - velocity * interval, time - interval)
	var acceleration := absf(ahead + behind - 2.0 * center) / (interval * interval)
	var chop := 0.0
	for i in range(Water.SWELL_COUNT, Water.WAVE_COUNT):
		chop += Water.wave_shapes[i].x
	var roughness := clampf(chop / 0.18 * 0.65 + acceleration * 0.035, 0.0, 1.0)
	if roughness < 0.05:
		distance = 0.0
		return 0.0
	# Uneven chop makes groups of impacts separated by longer quieter glides.
	# Faster travel and rougher water shorten the interval between contacts.
	distance += state.speed * delta * roughness
	if distance < next_contact:
		return 0.0
	distance -= next_contact
	next_contact = random.randf_range(0.65, 2.40)
	var rising_water := maxf((ahead - center) / interval, 0.0)
	var intensity := clampf(roughness * 0.5 + acceleration * 0.045 + rising_water * 0.12, 0.15, 1.0)
	_play_impact(intensity)
	return intensity


func _play_impact(intensity: float) -> void:
	if DisplayServer.get_name() == "headless" or volume_multiplier <= 0.0:
		return
	var voice := voices[voice_index]
	voice_index = (voice_index + 1) % voices.size()
	voice.stream = samples[random.randi_range(0, samples.size() - 1)]
	voice.volume_db = lerpf(-24.0, -8.0, intensity) + random.randf_range(-2.0, 2.0) + linear_to_db(volume_multiplier)
	voice.pitch_scale = random.randf_range(0.83, 1.20)
	voice.play()


func pause(value: bool) -> void:
	for voice in voices:
		voice.stream_paused = value


func reset() -> void:
	distance = 0.0
	next_contact = 1.0
	for voice in voices:
		voice.stop()
