shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float wave_time = 0.0;
uniform float mesh_time = 0.0;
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
	vec2 point = world_position.xz + vec2(world_position.y * 0.7, -wave_time * 0.8);
	float froth = smoothstep(0.12, 0.78, lip_noise(point * 3.5) + 0.35 * lip_noise(point * 12.0));
	float lip = smoothstep(0.30, 0.68, UV.y);
	vec3 aerated = mix(vec3(0.58, 0.87, 0.86), vec3(1.0, 1.0, 0.98), froth);
	ALBEDO = mix(COLOR.rgb, aerated, lip);
	ALPHA = COLOR.a * mix(0.82, 1.0, froth);
}
