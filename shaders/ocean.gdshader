shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, cull_disabled;

#include "res://shaders/water_surface.gdshaderinc"

varying vec3 sea_position;
varying vec2 coast_delay_gradient;
varying vec2 coast_gain_gradient;
varying vec2 coast_depth_gradient;

uniform float shore_breakers = 1.0;
uniform vec2 wind_flow = vec2(0.0, 1.0);
uniform vec2 swell_flow = vec2(0.0, 1.0);
uniform float ripple_strength = 1.0;
uniform float whitecap_activity = 1.0;
uniform vec3 sun_direction = vec3(-0.39, 0.74, 0.54);

vec2 wave_coordinates(vec2 p) {
	vec2 across = vec2(wind_flow.y, -wind_flow.x);
	return vec2(dot(p, across), dot(p, wind_flow));
}

float hash_noise(vec2 p) {
	return fract(sin(dot(p, vec2(123.34, 456.21))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 blend = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_noise(cell), hash_noise(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash_noise(cell + vec2(0.0, 1.0)), hash_noise(cell + vec2(1.0, 1.0)), blend.x), blend.y);
}


void vertex() {
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec4 coast = coastal_sample(point);
	VERTEX.y += surface_elevation(point, coast);
	sea_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Coastal-field gradients change on the 3 m seabed grid. Interpolate
	// them across the dense surface mesh, rather than fetching four depth
	// samples again for every rendered pixel.
	vec4 x_plus = coastal_sample(point + vec2(0.1, 0.0));
	vec4 x_minus = coastal_sample(point - vec2(0.1, 0.0));
	vec4 z_plus = coastal_sample(point + vec2(0.0, 0.1));
	vec4 z_minus = coastal_sample(point - vec2(0.0, 0.1));
	coast_delay_gradient = vec2(x_plus.x - x_minus.x, z_plus.x - z_minus.x) / 0.2;
	coast_gain_gradient = vec2(coastal_gain(x_plus) - coastal_gain(x_minus), coastal_gain(z_plus) - coastal_gain(z_minus)) / 0.2;
	coast_depth_gradient = vec2(x_plus.z - x_minus.z, z_plus.z - z_minus.z) / 0.2;
}

void fragment() {
	vec2 p = sea_position.xz;

	vec4 coast = coastal_sample(p);
	float gain = coastal_gain(coast);
	float chop_gain = smoothstep(0.0, 0.6, coast.z);
	vec2 delay_gradient = coast_delay_gradient;
	vec2 gain_gradient = coast_gain_gradient;
	vec2 local_flow = normalize(swell_flow + delay_gradient);
	float depth = smoothstep(0.6, 10.0, coast.z);
	vec3 shallow = vec3(0.17, 0.71, 0.57);
	vec3 deep = vec3(0.023, 0.31, 0.49);
	vec3 water_color = mix(shallow, deep, depth);
	vec2 wave_point = wave_coordinates(p);
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - sea_position);
	float distance_to_camera = distance(CAMERA_POSITION_WORLD, sea_position);
	float detail_fade = 1.0 - smoothstep(65.0, 180.0, distance_to_camera);
	float chop_fade = 1.0 - smoothstep(115.0, 300.0, distance_to_camera);

	// The superposition of directional gravity waves creates irregular sets.
	// Exact derivatives produce the normal and locate the high, steep crests.
	vec2 swell_gradient = vec2(0.0);
	vec2 chop_gradient = vec2(0.0);
	float swell_height = 0.0;
	float chop_height = 0.0;
	float swell_curvature = 0.0;
	float chop_curvature = 0.0;
	for (int i = 0; i < WAVE_COUNT; i++) {
		vec4 wave = wave_vectors[i];
		vec4 shape = wave_shapes[i];
		float phase = component_phase(p, wave, shape, coast.x);
		float amplitude = shape.x * mix(chop_gain, gain, shape.w);
		vec2 direction = wave.xy + delay_gradient * shape.w;
		float sine = sin(phase);
		float cosine = cos(phase);
		float elevation = amplitude * wave_profile(sine, shape.z);
		float slope = amplitude * wave.z * cosine * (1.0 + 4.0 * shape.z * sine);
		float curvature = amplitude * wave.z * wave.z * dot(direction, direction) * (sine - 4.0 * shape.z * (1.0 - 2.0 * sine * sine));
		swell_height += elevation * shape.w;
		chop_height += elevation * (1.0 - shape.w);
		swell_gradient += (direction * slope + gain_gradient * shape.x * wave_profile(sine, shape.z)) * shape.w;
		chop_gradient += direction * slope * (1.0 - shape.w);
		swell_curvature += curvature * shape.w;
		chop_curvature += curvature * (1.0 - shape.w);
	}

	float raw_swell = swell_height;
	float raw_front_slope = -dot(swell_gradient, local_flow);
	float response = (limit_swell(raw_swell + 0.01, coast.z) - limit_swell(raw_swell - 0.01, coast.z)) / 0.02;
	vec2 depth_gradient = coast_depth_gradient;
	float depth_response = (limit_swell(raw_swell, coast.z + 0.01) - limit_swell(raw_swell, coast.z - 0.01)) / 0.02;
	swell_gradient = swell_gradient * response + depth_gradient * depth_response;
	swell_height = limit_swell(raw_swell, coast.z);
	// A windy sea has a mixture of short gravity waves and finer wind ripples.
	// Their irregular phases break up the mirror-like reflection of the swell.
	vec2 ripple_direction = vec2(0.19, 3.65);
	vec2 secondary_direction = vec2(-0.46, 5.1);
	vec2 medium_direction = vec2(1.35, 9.4);
	vec2 fine_direction = vec2(-2.0, 15.6);
	vec2 tiny_direction = vec2(3.2, 26.0);
	float warp = value_noise(wave_point * vec2(0.41, 0.34));
	float fine_warp = value_noise(wave_point * vec2(1.3, 0.85) + vec2(0.0, -wave_time * 0.40));
	float ripple_phase = dot(wave_point, ripple_direction) - wave_time * 4.3 + (warp - 0.5) * 3.3 + (fine_warp - 0.5) * 1.2;
	float secondary_phase = dot(wave_point, secondary_direction) - wave_time * 5.7 - (warp - 0.5) * 2.1 + (fine_warp - 0.5) * 1.8;
	float medium_phase = dot(wave_point, medium_direction) - wave_time * 9.0 + warp * 3.7;
	float fine_phase = dot(wave_point, fine_direction) - wave_time * 12.4 + fine_warp * 4.0;
	float tiny_phase = dot(wave_point, tiny_direction) - wave_time * 17.0 - fine_warp * 5.0;
	float fine_fade = 1.0 - smoothstep(25.0, 105.0, distance_to_camera);
	float micro_fade = 1.0 - smoothstep(15.0, 65.0, distance_to_camera);
	float wind_texture = ripple_strength * (0.78 + 0.36 * warp);
	vec2 ripple_gradient = wind_texture * (
		detail_fade * (0.024 * ripple_direction * cos(ripple_phase) + 0.017 * secondary_direction * cos(secondary_phase)) +
		fine_fade * (0.014 * medium_direction * cos(medium_phase) + 0.009 * fine_direction * cos(fine_phase)) +
		micro_fade * 0.005 * tiny_direction * cos(tiny_phase));
	vec2 across = vec2(wind_flow.y, -wind_flow.x);
	vec2 world_gradient = swell_gradient + chop_gradient * chop_fade + across * ripple_gradient.x + wind_flow * ripple_gradient.y;
	vec3 water_normal = normalize(vec3(-world_gradient.x, 1.0, -world_gradient.y));
	vec3 sun = normalize(sun_direction);
	float slope_light = clamp(0.50 + (dot(water_normal, sun) - sun.y) * 2.5, 0.0, 1.0);
	vec3 color = water_color * mix(0.55, 1.35, slope_light);
	color += clamp(swell_height, 0.0, 1.2) * vec3(0.018, 0.085, 0.073);
	color -= clamp(-swell_height, 0.0, 1.2) * vec3(0.004, 0.043, 0.048);

	// Angle-dependent reflection of the sky and concentrated sunlight.
	vec3 reflected = reflect(-to_camera, water_normal);
	vec3 sky_reflection = mix(vec3(0.69, 0.89, 0.91), vec3(0.30, 0.57, 0.78), clamp(reflected.y, 0.0, 1.0));
	float surface_roughness = clamp(ripple_strength * 0.65, 0.0, 1.0);
	float fresnel = 0.025 + 0.76 * pow(1.0 - clamp(dot(water_normal, to_camera), 0.0, 1.0), 4.5);
	fresnel *= 1.0 - 0.17 * surface_roughness;
	color = mix(color, sky_reflection, fresnel);
	vec3 half_direction = normalize(sun + to_camera);
	float reflection_alignment = max(dot(water_normal, half_direction), 0.0);
	float sunlight = 0.10 * pow(reflection_alignment, mix(19.0, 28.0, surface_roughness)) +
		0.65 * pow(reflection_alignment, mix(105.0, 165.0, surface_roughness));
	color += vec3(1.0, 0.93, 0.75) * sunlight;

	// Caps appear on the actual combined wave crests, especially where the
	// local height and curvature indicate a steep wave in a set. Aerated
	// water trails down the advancing face and breaks into little patches.
	float front_slope = -dot(swell_gradient, local_flow);
	float high_crest = smoothstep(0.24, 0.75, swell_height);
	float steep_crest = smoothstep(0.035, 0.105, swell_curvature);
	float crest_width = clamp(fwidth(swell_height) * 0.6, 0.008, 0.09);
	float crest_line = 1.0 - smoothstep(0.035, 0.14 + crest_width, abs(front_slope));
	vec2 foam_point = wave_point - vec2(0.0, wave_time * 0.85);
	float patch = smoothstep(0.29, 0.63, value_noise(foam_point * vec2(0.23, 0.32)));
	float bubbles = value_noise(foam_point * vec2(3.4, 2.3));
	float bubble_detail = mix(0.90, 0.65 + 0.35 * smoothstep(0.28, 0.70, bubbles), detail_fade);
	float foam_core = high_crest * steep_crest * crest_line * patch * bubble_detail;
	float foam_trail = high_crest * smoothstep(0.025, 0.12, swell_curvature) * smoothstep(0.045, 0.17, front_slope);
	foam_trail *= smoothstep(0.43, 0.81, bubbles) * patch * 0.48;
	// Wind-driven white horses occur on much shorter waves than the
	// occasional spilling swell breakers. Keep the patches broken along
	// the crest and advect each scale downwind with the moving chop.
	float threshold = clamp(0.84 - 0.34 * whitecap_activity, 0.16, 0.84);
	float cap_gain = clamp(0.35 + whitecap_activity * 0.85, 0.0, 1.0) *
		smoothstep(0.0, 0.12, whitecap_activity);
	vec2 chop_foam_point = wave_point - vec2(0.0, wave_time * 1.20);
	float patch_shape = value_noise(chop_foam_point * vec2(0.65, 0.62)) * 0.75 +
		value_noise(chop_foam_point * vec2(2.1, 2.7)) * 0.25;
	float cap_patch = smoothstep(threshold, threshold + 0.16, patch_shape);
	float chop_face = -dot(chop_gradient, wind_flow);
	float cap_ridge = 1.0 - smoothstep(0.025, 0.095, abs(chop_face));
	float cap_height = smoothstep(0.012, 0.058, chop_height);
	float cap_curvature = smoothstep(0.025, 0.10, chop_curvature);
	float short_crest = cap_height * cap_curvature * cap_ridge * cap_patch * 1.35;
	float short_trail = smoothstep(0.012, 0.065, chop_height) * cap_curvature *
		smoothstep(0.015, 0.085, chop_face) * cap_patch * 0.55;
	float cap_fade = 1.0 - smoothstep(160.0, 530.0, distance_to_camera);
	float chop_foam = max(short_crest, short_trail) * cap_fade;

	// Fine ripples give a second population of shorter, scattered caps.
	// Their phase is the same one used by the surface normal, rather than
	// a stationary white noise texture pasted onto the water.
	vec2 ripple_foam_point = wave_point - vec2(0.0, wave_time * 0.9) + vec2(warp - 0.5, fine_warp - 0.5) * 0.85;
	float ripple_patch_shape = value_noise(ripple_foam_point * vec2(1.2, 1.25)) * 0.74 +
		value_noise(ripple_foam_point * vec2(4.8, 5.1)) * 0.26;
	float ripple_patch = smoothstep(threshold + 0.04, threshold + 0.20, ripple_patch_shape);
	float secondary_patch = smoothstep(threshold + 0.12, threshold + 0.27,
		value_noise(ripple_foam_point * vec2(1.65, 1.8) + vec2(31.0, 12.0)));
	float little_caps = smoothstep(0.84, 0.99, sin(ripple_phase + (fine_warp - 0.5) * 0.60)) * ripple_patch;
	float tiny_caps = smoothstep(0.91, 0.997, sin(secondary_phase)) * secondary_patch * 0.70;
	float ripple_cap_fade = 1.0 - smoothstep(95.0, 285.0, distance_to_camera);
	float ripple_foam = max(little_caps, tiny_caps) * 0.88 * ripple_cap_fade;
	chop_foam = clamp(max(chop_foam, ripple_foam) * cap_gain *
		mix(0.82, 1.0, bubble_detail), 0.0, 0.99);
	float shore_noise = value_noise(p * 0.62 + vec2(0.0, -wave_time * 0.25));
	float foam_band = 1.0 - smoothstep(0.035, 0.18, abs(coast.z + swell_height + chop_height - 0.035));
	float shore_foam = foam_band * (0.30 + 0.62 * smoothstep(0.30, 0.75, shore_noise));
	// Depth-limited peeling foam follows the actual moving wavefront as it
	// intersects the reef. The deeper shoulder stays green and unbroken.
	float breaking = smoothstep(0.55, 0.9, 2.0 * raw_swell / max(coast.z, 0.1));
	float foamy_face = max(crest_line, smoothstep(0.015, 0.16, raw_front_slope) * 0.95);
	float reef_foam = clamp(shore_breakers * breaking * smoothstep(0.10, 0.32, raw_swell) *
		foamy_face * mix(0.82, 1.0, bubble_detail), 0.0, 1.0);
	float foam = max(max(foam_core, foam_trail), max(max(chop_foam, shore_foam), reef_foam));
	color = mix(color, vec3(0.94, 0.99, 0.98), foam);
	// Keep the procedural water lighting, with part of its colour supplied
	// by the shadowed sun so the moving rig and rider cast onto the waves.
	ALBEDO = clamp(color, vec3(0.0), vec3(1.0));
	EMISSION = ALBEDO * 0.42;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += vec3(0.58 * ATTENUATION);
	}
}
