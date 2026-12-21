const int WAVE_COUNT = 10;
uniform float wave_time = 0.0;
uniform vec2 tidal_displacement = vec2(0.0);
uniform vec2 tidal_velocity = vec2(0.0);
// Periodic 2048px foam coverage, cellular bubbles and fine grain.
uniform sampler2D whitewater_pattern : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D coastal_field : filter_linear, repeat_disable;
uniform vec2 coastal_flow = vec2(0.0, -1.0);
uniform vec2 coastal_across = vec2(1.0, 0.0);
uniform float coastal_grid_size = 193.0;
uniform float coastal_grid_step = 3.0;
uniform float coastal_extent = 288.0;
uniform vec2 coastal_center = vec2(0.0);
uniform bool real_coast = false;
uniform sampler2D terrain_field : filter_linear, repeat_disable;
uniform vec2 terrain_origin;
uniform float terrain_step = 10.0408676;
uniform vec2 terrain_grid_size;
uniform float swell_reference_height = 0.92;
uniform float swell_wind_bias = 0.0;
uniform vec2 swell_profile_extras = vec2(0.0);
uniform float tide = 0.0;
uniform bool barrel_enabled = false;
uniform sampler2D barrel_field : filter_linear, repeat_disable;
uniform vec2 barrel_origin;
uniform float barrel_extent = 153.6;
uniform float barrel_resolution = 192.0;
uniform vec2 barrel_velocity;
uniform float barrel_time = 0.0;
uniform bool break_energy_enabled = false;
uniform sampler2D break_energy_field : filter_linear, repeat_disable;
uniform vec2 break_energy_origin;
uniform vec2 break_energy_velocity;
uniform float break_energy_time = 0.0;
uniform float break_energy_extent = 192.0;
uniform float break_energy_resolution = 128.0;

float broken_energy(vec2 p) {
	if (!break_energy_enabled) {
		return 0.0;
	}
	vec2 uv = (p - break_energy_origin - break_energy_velocity * clamp(wave_time - break_energy_time, 0.0, 0.10)) / break_energy_extent;
	if (any(lessThan(uv, vec2(0.5 / break_energy_resolution))) || any(greaterThanEqual(uv, vec2(1.0 - 0.5 / break_energy_resolution)))) {
		return 0.0;
	}
	return textureLod(break_energy_field, uv, 0.0).r;
}

float barrel_depression(vec2 p) {
	if (!barrel_enabled) {
		return 0.0;
	}
	vec2 uv = (p - barrel_origin - barrel_velocity * clamp(wave_time - barrel_time, 0.0, 0.08)) / barrel_extent;
	if (any(lessThan(uv, vec2(0.5 / barrel_resolution))) || any(greaterThanEqual(uv, vec2(1.0 - 0.5 / barrel_resolution)))) {
		return 0.0;
	}
	return textureLod(barrel_field, uv, 0.0).r;
}
// Direction X/Z, wave number, frequency; amplitude, phase, sharpness, swell flag.
uniform vec4 wave_vectors[10];
uniform vec4 wave_shapes[10];

vec4 coastal_sample(vec2 p) {
	vec2 grid = (vec2(dot(p - coastal_center, coastal_across), dot(p - coastal_center, coastal_flow)) + vec2(coastal_extent)) / coastal_grid_step;
	vec4 coast = textureLod(coastal_field, (grid + vec2(0.5)) / coastal_grid_size, 0.0);
	if (real_coast) {
		vec2 pixel = (p - terrain_origin) / terrain_step;
		bool inside = all(greaterThanEqual(pixel, vec2(0.0))) && all(lessThan(pixel, terrain_grid_size - vec2(1.0)));
		coast.z = tide + (inside ? -textureLod(terrain_field, (pixel + vec2(0.5)) / terrain_grid_size, 0.0).r : 22.0);
	}
	return coast;
}

float coastal_gain(vec4 coast) {
	return coast.y * min(1.0, coast.w * 0.95 / max(swell_reference_height, 0.05));
}

float component_phase(vec2 p, vec4 wave, vec4 shape, float delay) {
	return (dot(p - tidal_displacement, wave.xy) + delay * shape.w) * wave.z - wave_time * wave.w + shape.y;
}

float wave_profile(float sine, float cosine, float sharpness, vec2 extras) {
	return sine + sharpness * (2.0 * sine * sine - 1.0) + extras.x * (4.0 * sine * sine * sine - 3.0 * sine) + extras.y * 2.0 * sine * cosine;
}

float depth_break_factor(float ratio) {
	float shift = -0.09 * swell_wind_bias;
	return smoothstep(0.55 + shift, 0.90 + shift, ratio);
}

float limit_swell(float elevation, float local_depth) {
	float h = max(local_depth, 0.0);
	float knee = h * (elevation >= 0.0 ? 0.44 - 0.035 * swell_wind_bias : 0.38);
	float span = h * (elevation >= 0.0 ? 0.68 : 0.58) - knee;
	float excess = max(abs(elevation) - knee, 0.0);
	return sign(elevation) * (min(abs(elevation), knee) + span * excess / max(span + excess, 0.001));
}

float tidal_wave_gain(vec4 wave) {
	return clamp(1.0 - 0.35 * dot(wave.xy, tidal_velocity) * wave.z / wave.w, 0.85, 1.30);
}

float surface_elevation_filtered(vec2 point, vec4 coast, vec2 delay_gradient, float grid_spacing) {
	float gain = coastal_gain(coast) * sqrt(max(0.0, 1.0 - broken_energy(point)));
	float chop_gain = smoothstep(0.0, 0.6, coast.z);
	float swell = 0.0;
	float chop = 0.0;
	for (int i = 0; i < WAVE_COUNT; i++) {
		vec4 wave = wave_vectors[i];
		vec4 shape = wave_shapes[i];
		float phase = component_phase(point, wave, shape, coast.x);
		float elevation = shape.x * tidal_wave_gain(wave) * mix(chop_gain, gain, shape.w) * wave_profile(sin(phase), cos(phase), shape.z, swell_profile_extras * shape.w);
		// A coarse distant mesh cannot resolve wavelengths shorter than
		// several cells. Keep their lighting detail but avoid aliasing them
		// into jagged geometric spikes.
		if (grid_spacing > 0.0) {
			float local_number = wave.z * length(wave.xy + delay_gradient * shape.w);
			float cells_per_wave = 6.2831853 / max(local_number * grid_spacing, 0.001);
			elevation *= smoothstep(2.0, 4.0, cells_per_wave);
		}
		swell += elevation * shape.w;
		chop += elevation * (1.0 - shape.w);
	}
	float limited = limit_swell(swell, coast.z);
	float depression = min(barrel_depression(point), max(0.0, limited + max(coast.z, 0.0) * 0.58));
	return tide + limited - depression + chop;
}

float surface_elevation(vec2 point, vec4 coast) {
	return surface_elevation_filtered(point, coast, vec2(0.0), 0.0);
}
