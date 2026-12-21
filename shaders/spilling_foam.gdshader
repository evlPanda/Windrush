shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://shaders/water_surface.gdshaderinc"

uniform float mesh_time = 0.0;
uniform vec3 foam_light = vec3(1.0);
uniform float mean_sea_level = -0.08;
varying vec3 foam_world;
varying float opacity;

float hash_noise(vec2 p) {
	return fract(sin(dot(p, vec2(123.34, 456.21))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_noise(cell), hash_noise(cell + vec2(1.0, 0.0)), f.x),
		mix(hash_noise(cell + vec2(0.0, 1.0)), hash_noise(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	opacity = COLOR.a;
	VERTEX.xz += UV2 * clamp(wave_time - mesh_time, 0.0, 0.08);
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	// Mesh Y stores the height of the foam above the sea. Sample the same
	// moving wave field in the GPU vertex stage every rendered frame.
	VERTEX.y += mean_sea_level + surface_elevation(point, coastal_sample(point)) - MODEL_MATRIX[3].y;
	foam_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = foam_world.xz;
	float swirls = value_noise(p * 3.3 + vec2(0.0, wave_time * 0.8));
	float bubbles = value_noise(p * 12.0 + vec2(wave_time * 0.5, -wave_time * 1.4));
	float white = smoothstep(0.10, 0.72, swirls + bubbles * 0.30);
	ALBEDO = mix(vec3(0.44, 0.76, 0.78), vec3(1.0, 0.99, 0.97), white) * foam_light;
	ALPHA = opacity * smoothstep(0.06, 0.52, swirls + bubbles * 0.25);
}
