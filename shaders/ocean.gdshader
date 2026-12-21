shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, cull_disabled;

#include "res://shaders/water_surface.gdshaderinc"

varying vec3 sea_position;
varying vec2 coast_delay_gradient;
varying vec2 coast_gain_gradient;
varying vec2 coast_depth_gradient;
varying vec2 barrel_gradient;
varying flat float crest_surface;
varying vec3 crest_world_normal;

uniform float shore_breakers = 1.0;
uniform vec2 wind_flow = vec2(0.0, 1.0);
uniform vec2 swell_flow = vec2(0.0, 1.0);
uniform float ripple_strength = 1.0;
uniform float whitecap_activity = 1.0;
uniform bool gusts_enabled = false;
uniform sampler2D gust_field : filter_linear, repeat_enable;
uniform vec2 gust_period = vec2(1.0);
uniform float gust_time_scale = 0.0;
uniform vec2 gust_amounts = vec2(0.0);
uniform float gust_mean_knots = 17.0;
uniform bool wind_shadows_enabled = false;
uniform sampler2D wind_shadow_field : filter_linear, repeat_disable;
uniform float wind_shadow_strength = 0.85;
uniform vec2 wind_shadow_center;
uniform vec2 wind_shadow_flow;
uniform vec2 wind_shadow_across;
uniform float wind_shadow_extent;
uniform float wind_shadow_grid_step;
uniform float wind_shadow_grid_size;

float whitecap_wind_factor(float knots) {
	return smoothstep(7.0, 17.0, knots) + 0.45 * smoothstep(17.0, 30.0, knots);
}
uniform vec3 sun_direction = vec3(-0.39, 0.74, 0.54);
uniform float sun_strength = 1.0;
uniform float crest_mesh_time = 0.0;
uniform vec2 ocean_grid_center = vec2(0.0);
uniform float ocean_detail_half_width = 160.0;
uniform float ocean_outer_spacing = 8.86;
uniform vec3 sun_tint = vec3(1.0, 0.93, 0.75);
uniform vec3 water_light = vec3(1.0);
uniform vec3 sky_reflection_top = vec3(0.30, 0.57, 0.78);
uniform vec3 sky_reflection_horizon = vec3(0.69, 0.89, 0.91);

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
	crest_surface = UV.x < -0.5 ? 1.0 : 0.0;
	crest_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (crest_surface > 0.5) {
		VERTEX.xz += UV2 * clamp(wave_time - crest_mesh_time, 0.0, 0.08);
	}
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	barrel_gradient = vec2(0.0);
	if (barrel_enabled) {
		barrel_gradient = vec2(
			barrel_depression(point + vec2(0.3, 0.0)) - barrel_depression(point - vec2(0.3, 0.0)),
			barrel_depression(point + vec2(0.0, 0.3)) - barrel_depression(point - vec2(0.0, 0.3))) / 0.6;
	}
	vec4 coast = coastal_sample(point);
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
	if (crest_surface < 0.5) {
		vec2 from_center = abs(point - ocean_grid_center);
		float distance_to_grid_center = max(from_center.x, from_center.y);
		float coarse_blend = smoothstep(ocean_detail_half_width * 0.60, ocean_detail_half_width, distance_to_grid_center);
		float horizon_blend = smoothstep(550.0, 780.0, distance_to_grid_center);
		float grid_spacing = mix(ocean_outer_spacing * coarse_blend, 125.0, horizon_blend);
		VERTEX.y += surface_elevation_filtered(point, coast, coast_delay_gradient, grid_spacing);
	}
	sea_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = sea_position.xz;
	float depression = barrel_depression(p);
	// The continuous ocean remains below the lofted breaker. Only very
	// weak ends of the crest mesh are hidden, leaving no holes in the sea.
	if (crest_surface > 0.5 && COLOR.a < 0.06) {
		discard;
	}
	float local_wind_ratio = 1.0;
	float local_whitecaps = whitecap_activity;
	if (gusts_enabled) {
		vec2 across_wind = vec2(wind_flow.y, -wind_flow.x);
		vec2 gust_uv = vec2(dot(p, wind_flow), dot(p, across_wind)) / gust_period - vec2(wave_time * gust_time_scale, 0.0);
		vec2 patch_wind = texture(gust_field, gust_uv).rg;
		local_wind_ratio += gust_amounts.x * patch_wind.x - gust_amounts.y * patch_wind.y * (1.0 - patch_wind.x);
	}
	if (wind_shadows_enabled) {
		vec2 offset = p - wind_shadow_center;
		vec2 grid = (vec2(dot(offset, wind_shadow_across), dot(offset, wind_shadow_flow)) + vec2(wind_shadow_extent)) / wind_shadow_grid_step;
		if (all(greaterThanEqual(grid, vec2(0.0))) && all(lessThan(grid, vec2(wind_shadow_grid_size - 1.0)))) {
			float shelter = texture(wind_shadow_field, (grid + vec2(0.5)) / wind_shadow_grid_size).r;
			local_wind_ratio *= 1.0 - shelter * wind_shadow_strength;
		}
	}
	local_whitecaps = clamp(whitecap_activity * whitecap_wind_factor(gust_mean_knots * local_wind_ratio) /
		max(whitecap_wind_factor(gust_mean_knots), 0.001), 0.0, 2.5);

	vec4 coast = coastal_sample(p);
	float lost_energy = broken_energy(p);
	float wave_amplitude = sqrt(max(0.0, 1.0 - lost_energy));
	float gain = coastal_gain(coast) * wave_amplitude;
	float chop_gain = smoothstep(0.0, 0.6, coast.z);
	vec2 delay_gradient = coast_delay_gradient;
	vec2 gain_gradient = coast_gain_gradient;
	vec2 local_flow = normalize(swell_flow + delay_gradient);
	float depth = smoothstep(0.6, 10.0, coast.z);
	vec3 shallow = vec3(0.17, 0.71, 0.57);
	vec3 deep = vec3(0.023, 0.31, 0.49);
	vec3 water_color = mix(shallow, deep, depth);
	vec2 wave_point = wave_coordinates(p - tidal_displacement);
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
		float current_gain = tidal_wave_gain(wave);
		float amplitude = shape.x * current_gain * mix(chop_gain, gain, shape.w);
		vec2 direction = wave.xy + delay_gradient * shape.w;
		float sine = sin(phase);
		float cosine = cos(phase);
		vec2 extras = swell_profile_extras * shape.w;
		float profile = wave_profile(sine, cosine, shape.z, extras);
		float elevation = amplitude * profile;
		float slope = amplitude * wave.z * (cosine * (1.0 + 4.0 * shape.z * sine + extras.x * (12.0 * sine * sine - 3.0)) + 2.0 * extras.y * (cosine * cosine - sine * sine));
		float curvature = amplitude * wave.z * wave.z * dot(direction, direction) *
			(sine - 4.0 * shape.z * (cosine * cosine - sine * sine) + 9.0 * extras.x * (4.0 * sine * sine * sine - 3.0 * sine) + 8.0 * extras.y * sine * cosine);
		swell_height += elevation * shape.w;
		chop_height += elevation * (1.0 - shape.w);
		swell_gradient += (direction * slope + gain_gradient * wave_amplitude * shape.x * current_gain * profile) * shape.w;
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
	swell_height -= min(depression, max(0.0, swell_height + max(coast.z, 0.0) * 0.58));
	swell_gradient -= barrel_gradient;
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
	float wind_texture = ripple_strength * (0.78 + 0.36 * warp) * local_wind_ratio;
	vec2 ripple_gradient = wind_texture * (
		detail_fade * (0.024 * ripple_direction * cos(ripple_phase) + 0.017 * secondary_direction * cos(secondary_phase)) +
		fine_fade * (0.014 * medium_direction * cos(medium_phase) + 0.009 * fine_direction * cos(fine_phase)) +
		micro_fade * 0.005 * tiny_direction * cos(tiny_phase));
	vec2 across = vec2(wind_flow.y, -wind_flow.x);
	vec2 world_gradient = swell_gradient + chop_gradient * chop_fade + across * ripple_gradient.x + wind_flow * ripple_gradient.y;
	vec3 water_normal = normalize(vec3(-world_gradient.x, 1.0, -world_gradient.y));
	vec2 crest_texture_point = vec2(dot(p, vec2(local_flow.y, -local_flow.x)), sea_position.y + dot(p, local_flow) * 0.40);
	float lip_detail = 0.0;
	float lip_froth = 0.0;
	if (crest_surface > 0.5) {
		// The freely overturning mesh supplies its own normal, including
		// the underside of the lip. Apply the same fine wind ripples.
		vec3 loft_normal = normalize(crest_world_normal);
		loft_normal *= dot(loft_normal, to_camera) >= 0.0 ? 1.0 : -1.0;
		vec2 texture_gradient = across * ripple_gradient.x + wind_flow * ripple_gradient.y;
		vec3 rippled_normal = normalize(loft_normal - vec3(texture_gradient.x, 0.0, texture_gradient.y) * 0.75);
		// World-XZ ripples stretch on the vertical jet. Small surface-space
		// ripples and entrained bubbles retain detail through the curl.
		vec3 crest_tangent = vec3(local_flow.y, 0.0, -local_flow.x);
		vec3 crest_cross = normalize(cross(loft_normal, crest_tangent));
		crest_tangent = normalize(cross(crest_cross, loft_normal));
		float swirls = value_noise(crest_texture_point * vec2(2.0, 3.0) + vec2(0.0, -wave_time * 0.5));
		vec3 lip_texture = texture(whitewater_pattern, (crest_texture_point + vec2(wave_time * 0.09, -wave_time * 0.21)) * vec2(0.18, 0.24)).rgb;
		lip_detail = lip_texture.r;
		lip_froth = mix(lip_texture.g, lip_texture.b, 0.25);
		float micro = fine_fade * (0.009 + 0.015 * COLOR.b);
		rippled_normal = normalize(rippled_normal + micro * (
			crest_tangent * cos(crest_texture_point.x * 8.9 + swirls * 4.3) +
			crest_cross * cos(crest_texture_point.y * 14.5 + swirls * 5.0)));
		// Preserve the underlying ocean's normal at the joined shoulders.
		float join_weight = smoothstep(0.04, 0.20, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y));
		join_weight *= smoothstep(0.03, 0.55, COLOR.a);
		water_normal = normalize(mix(water_normal, rippled_normal, join_weight));
	}
	vec3 sun = normalize(sun_direction);
	float slope_light = clamp(0.50 + (dot(water_normal, sun) - sun.y) * 2.5 * sun_strength, 0.0, 1.0);
	vec3 color = water_color * mix(0.55, 1.35, slope_light);
	color += clamp(swell_height, 0.0, 1.2) * vec3(0.018, 0.085, 0.073);
	color -= clamp(-swell_height, 0.0, 1.2) * vec3(0.004, 0.043, 0.048);

	// Angle-dependent reflection of the sky and concentrated sunlight.
	vec3 reflected = reflect(-to_camera, water_normal);
	vec3 sky_reflection = mix(sky_reflection_horizon, sky_reflection_top, clamp(reflected.y, 0.0, 1.0));
	float surface_roughness = clamp(ripple_strength * 0.65 * local_wind_ratio, 0.0, 1.0);
	if (crest_surface > 0.5) {
		surface_roughness = clamp(surface_roughness + COLOR.b * 0.18 * lip_detail, 0.0, 1.0);
	}
	float fresnel = 0.025 + 0.76 * pow(1.0 - clamp(dot(water_normal, to_camera), 0.0, 1.0), 4.5);
	fresnel *= 1.0 - 0.17 * surface_roughness;
	color = mix(color, sky_reflection, fresnel);
	// Puffs darken and roughen the water, giving visible advance warning.
	color *= clamp(1.0 - 0.63 * (local_wind_ratio - 1.0), 0.68, 1.15);
	vec3 half_direction = normalize(sun + to_camera + vec3(0.0, 0.00001, 0.0));
	float reflection_alignment = max(dot(water_normal, half_direction), 0.0);
	float sunlight = 0.10 * pow(reflection_alignment, mix(19.0, 28.0, surface_roughness)) +
		0.65 * pow(reflection_alignment, mix(105.0, 165.0, surface_roughness));
	color += sun_tint * sunlight * sun_strength;
	if (crest_surface > 0.5) {
		color *= 1.0 - 0.35 * COLOR.r * smoothstep(0.12, 0.85, -water_normal.y);
	}

	// Caps appear on the actual combined wave crests, especially where the
	// local height and curvature indicate a steep wave in a set. Aerated
	// water trails down the advancing face and breaks into little patches.
	float front_slope = -dot(swell_gradient, local_flow);
	float high_crest = smoothstep(0.24, 0.75, swell_height);
	float steep_crest = smoothstep(0.035, 0.105, swell_curvature);
	float crest_width = clamp(fwidth(swell_height) * 0.6, 0.008, 0.09);
	float crest_line = 1.0 - smoothstep(0.035, 0.14 + crest_width, abs(front_slope));
	vec2 foam_point = wave_point - vec2(0.0, wave_time * 0.85);
	// Smooth, domain-warped coverage controls the large patches. The
	// independent, much finer cellular texture breaks the edges into foam
	// filaments and holes. Mipmaps blend these naturally in the distance.
	vec3 swell_foam_texture = texture(whitewater_pattern, foam_point * vec2(0.037, 0.050)).rgb;
	vec3 foam_detail = texture(whitewater_pattern, foam_point * vec2(0.33, 0.43) + vec2(0.37, 0.19)).rgb;
	float patch = smoothstep(0.28, 0.64, swell_foam_texture.r + (foam_detail.b - 0.5) * 0.14);
	float bubbles = foam_detail.g;
	float bubble_detail = mix(0.87, mix(0.47, 1.0, smoothstep(0.10, 0.78, bubbles * 0.73 + foam_detail.b * 0.42)), fine_fade);
	float foam_core = high_crest * steep_crest * crest_line * patch * bubble_detail;
	float foam_trail = high_crest * smoothstep(0.025, 0.12, swell_curvature) * smoothstep(0.045, 0.17, front_slope);
	foam_trail *= smoothstep(0.43, 0.81, bubbles) * patch * 0.48;
	// Wind-driven white horses occur on much shorter waves than the
	// occasional spilling swell breakers. Keep the patches broken along
	// the crest and advect each scale downwind with the moving chop.
	float threshold = clamp(0.84 - 0.34 * local_whitecaps, 0.16, 0.84);
	float cap_gain = clamp(0.35 + local_whitecaps * 0.85, 0.0, 1.0) *
		smoothstep(0.0, 0.12, local_whitecaps);
	vec2 chop_foam_point = wave_point - vec2(0.0, wave_time * 1.20);
	vec3 chop_foam_texture = texture(whitewater_pattern, chop_foam_point * vec2(0.093, 0.13)).rgb;
	float patch_shape = chop_foam_texture.r + (chop_foam_texture.b - 0.5) * 0.19 + (chop_foam_texture.g - 0.35) * 0.10;
	float cap_patch = smoothstep(threshold - 0.025, threshold + 0.13, patch_shape);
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
	vec3 ripple_foam_texture = texture(whitewater_pattern, ripple_foam_point * vec2(0.19, 0.27) + vec2(0.14, 0.56)).rgb;
	float ripple_patch_shape = ripple_foam_texture.r + (ripple_foam_texture.b - 0.5) * 0.22;
	float ripple_patch = smoothstep(threshold + 0.02, threshold + 0.17, ripple_patch_shape);
	float secondary_patch = smoothstep(threshold + 0.09, threshold + 0.24,
		texture(whitewater_pattern, ripple_foam_point * vec2(0.24, 0.32) + vec2(0.72, 0.31)).r);
	float little_caps = smoothstep(0.84, 0.99, sin(ripple_phase + (fine_warp - 0.5) * 0.60)) * ripple_patch;
	float tiny_caps = smoothstep(0.91, 0.997, sin(secondary_phase)) * secondary_patch * 0.70;
	float ripple_cap_fade = 1.0 - smoothstep(95.0, 285.0, distance_to_camera);
	float ripple_foam = max(little_caps, tiny_caps) * 0.88 * ripple_cap_fade;
	chop_foam = clamp(max(chop_foam, ripple_foam) * cap_gain *
		mix(0.45, 1.0, bubble_detail), 0.0, 0.99);
	float shore_noise = texture(whitewater_pattern, (p + vec2(0.0, -wave_time * 0.25)) * 0.09).r;
	float foam_band = 1.0 - smoothstep(0.035, 0.18, abs(coast.z + swell_height + chop_height - 0.035));
	float shore_foam = foam_band * (0.30 + 0.62 * smoothstep(0.30, 0.75, shore_noise)) * bubble_detail;
	// Depth-limited peeling foam follows the actual moving wavefront as it
	// intersects the reef. The deeper shoulder stays green and unbroken.
	float breaking = depth_break_factor(2.0 * raw_swell / max(coast.z, 0.1));
	float foamy_face = max(crest_line, smoothstep(0.015, 0.16, raw_front_slope) * 0.95);
	float reef_foam = clamp(shore_breakers * breaking * smoothstep(0.10, 0.32, raw_swell) *
		foamy_face * mix(0.45, 1.0, bubble_detail), 0.0, 1.0);
	// The newly exposed face inside a barrel remains mostly green water.
	float barrel_clear = 1.0 - 0.80 * smoothstep(0.02, 0.35, depression);
	float foam = max(max(foam_core, foam_trail) * barrel_clear, max(max(chop_foam, shore_foam), reef_foam * barrel_clear));
	if (crest_surface > 0.5) {
		// Whitewater follows the pitching jet, not the whole wave face.
		float lip_position = UV.y + (lip_detail - 0.5) * 0.075;
		float jet = smoothstep(0.39, 0.51, lip_position) * (1.0 - smoothstep(0.58, 0.73, lip_position));
		float spilled = smoothstep(0.18, 0.36, lip_position) * (1.0 - smoothstep(0.70, 0.99, lip_position));
		float closeout = smoothstep(0.70, 0.96, COLOR.g) * smoothstep(0.40, 0.63, lip_position);
		float broken_foam = max(mix(spilled, jet, COLOR.r), closeout) * COLOR.b;
		// Irregular fine bubbles leave pockets of un-aerated green water
		// along the pitching lip rather than a solid white stripe.
		float aeration = mix(0.55, smoothstep(0.24, 0.74, lip_detail * 0.7 + lip_froth * 0.3 + patch * 0.12), fine_fade);
		broken_foam *= mix(0.30, 0.93, aeration);
		foam = max(foam * (1.0 - COLOR.r * 0.89) * 0.52, broken_foam);
	}
	// Spent wave energy appears as a turbulent whitewater patch on the
	// collapsed surface, travelling with the broken crest.
	float spent_foam = lost_energy * smoothstep(0.20, 0.72, swell_foam_texture.g * 0.55 + foam_detail.r * 0.55);
	foam = max(foam, spent_foam * 0.90);
	color = mix(color, vec3(0.94, 0.99, 0.98), clamp(foam, 0.0, 1.0));
	// Keep the procedural water lighting, with part of its colour supplied
	// by the shadowed sun so the moving rig and rider cast onto the waves.
	ALBEDO = clamp(color, vec3(0.0), vec3(1.0));
	EMISSION = ALBEDO * 0.42 * water_light;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += sun_tint * (0.58 * ATTENUATION * sun_strength);
	}
}
