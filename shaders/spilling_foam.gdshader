shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://shaders/water_surface.gdshaderinc"

uniform float mesh_time = 0.0;
uniform vec3 foam_light = vec3(1.0);
uniform float mean_sea_level = -0.08;
varying vec3 foam_world;
varying float coverage;

void vertex() {
	coverage = COLOR.a;
	VERTEX.xz += UV2 * clamp(wave_time - mesh_time, 0.0, 0.08);
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	// Mesh Y stores the height of the foam above the sea. Sample the same
	// moving wave field in the GPU vertex stage every rendered frame.
	VERTEX.y += mean_sea_level + surface_elevation(point, coastal_sample(point)) - MODEL_MATRIX[3].y;
	foam_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = foam_world.xz;
	vec3 froth = texture(whitewater_pattern, (p + vec2(0.0, wave_time * 0.32)) * 0.22).rgb;
	vec3 fine = texture(whitewater_pattern, (p + vec2(wave_time * 0.13, -wave_time * 0.36)) * 0.38 + vec2(0.32, 0.73)).rgb;
	float swirls = froth.r + (fine.b - 0.5) * 0.20;
	float bubbles = mix(froth.g, fine.g, 0.40);
	float white = smoothstep(0.20, 0.72, swirls + bubbles * 0.27);
	// Dissolve the edges and ageing foam by coverage; the surviving
	// whitewater is solid and writes depth like the underlying wave.
	if (coverage < mix(0.20, 0.08, white)) {
		discard;
	}
	ALBEDO = mix(vec3(0.44, 0.76, 0.78), vec3(1.0, 0.99, 0.97), white) * foam_light;
}
