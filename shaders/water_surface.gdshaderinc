const int WAVE_COUNT = 10;
uniform float wave_time = 0.0;
uniform sampler2D coastal_field : filter_linear, repeat_disable;
uniform vec2 coastal_flow = vec2(0.0, -1.0);
uniform vec2 coastal_across = vec2(1.0, 0.0);
uniform float swell_reference_height = 0.92;
uniform float tide = 0.0;
// Direction X/Z, wave number, frequency; amplitude, phase, sharpness, swell flag.
uniform vec4 wave_vectors[10];
uniform vec4 wave_shapes[10];

vec4 coastal_sample(vec2 p) {
	vec2 grid = (vec2(dot(p, coastal_across), dot(p, coastal_flow)) + vec2(288.0)) / 3.0;
	return textureLod(coastal_field, (grid + vec2(0.5)) / 193.0, 0.0);
}

float coastal_gain(vec4 coast) {
	return coast.y * min(1.0, coast.w * 0.95 / max(swell_reference_height, 0.05));
}

float component_phase(vec2 p, vec4 wave, vec4 shape, float delay) {
	return (dot(p, wave.xy) + delay * shape.w) * wave.z - wave_time * wave.w + shape.y;
}

float wave_profile(float sine, float sharpness) {
	return sine + sharpness * (2.0 * sine * sine - 1.0);
}

float limit_swell(float elevation, float local_depth) {
	float h = max(local_depth, 0.0);
	float knee = h * (elevation >= 0.0 ? 0.44 : 0.38);
	float span = h * (elevation >= 0.0 ? 0.24 : 0.20);
	float excess = max(abs(elevation) - knee, 0.0);
	return sign(elevation) * (min(abs(elevation), knee) + span * excess / max(span + excess, 0.001));
}

float surface_elevation(vec2 point, vec4 coast) {
	float gain = coastal_gain(coast);
	float chop_gain = smoothstep(0.0, 0.6, coast.z);
	float swell = 0.0;
	float chop = 0.0;
	for (int i = 0; i < WAVE_COUNT; i++) {
		vec4 wave = wave_vectors[i];
		vec4 shape = wave_shapes[i];
		float elevation = shape.x * mix(chop_gain, gain, shape.w) * wave_profile(sin(component_phase(point, wave, shape, coast.x)), shape.z);
		swell += elevation * shape.w;
		chop += elevation * (1.0 - shape.w);
	}
	return tide + limit_swell(swell, coast.z) + chop;
}
