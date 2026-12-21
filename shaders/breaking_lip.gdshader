shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float wave_time = 0.0;
uniform float mesh_time = 0.0;
uniform vec3 foam_light = vec3(1.0);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform float sun_strength = 1.0;
varying vec3 world_position;

float hash_noise(vec2 p) {
	return fract(sin(dot(p, vec2(123.34, 456.21))) * 43758.5453);
}

float lip_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_noise(cell), hash_noise(cell + vec2(1.0, 0.0)), f.x),
		mix(hash_noise(cell + vec2(0.0, 1.0)), hash_noise(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	VERTEX.xz += UV2 * clamp(wave_time - mesh_time, 0.0, 0.08);
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (COLOR.a < 0.06) {
		discard;
	}
	float plunge = COLOR.r;
	float collapse = smoothstep(0.70, 0.98, COLOR.g);
	vec2 point = world_position.xz + vec2(world_position.y * 0.7, -wave_time * 0.8);
	float noise = lip_noise(point * 3.5) + 0.35 * lip_noise(point * 12.0);
	float froth = smoothstep(0.12, 0.78, noise);
	// The pitching sheet is opaque geometry; the air pocket is genuinely
	// open beneath it. Only the aerated lip becomes whitewater.
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - world_position);
	vec3 normal = normalize(cross(dFdx(world_position), dFdy(world_position)));
	normal *= dot(normal, to_camera) >= 0.0 ? 1.0 : -1.0;
	float underside = 1.0 - smoothstep(-0.30, 0.35, normal.y);
	float diffuse = 0.55 + 0.45 * max(dot(normal, sun_direction), 0.0) * sun_strength;
	vec3 wall = mix(vec3(0.12, 0.61, 0.52), vec3(0.035, 0.29, 0.32), underside);
	float fresnel = pow(1.0 - clamp(dot(normal, to_camera), 0.0, 1.0), 4.0);
	wall = mix(wall * diffuse, vec3(0.49, 0.79, 0.81), fresnel * 0.45);
	float highlight = pow(max(dot(normal, normalize(sun_direction + to_camera + vec3(0.0, 0.00001, 0.0))), 0.0), 42.0);
	wall += vec3(0.90, 0.95, 0.82) * highlight * 0.23 * sun_strength;
	float spilling_foam = smoothstep(0.20, 0.63, UV.y);
	float jet_foam = smoothstep(0.69, 0.94, UV.y);
	float foam = mix(spilling_foam, jet_foam, plunge);
	foam = max(foam, collapse * smoothstep(0.32, 0.78, UV.y));
	vec3 aerated = mix(vec3(0.55, 0.84, 0.80), vec3(0.99, 1.0, 0.98), froth);
	ALBEDO = mix(wall, aerated, foam) * foam_light;
}
