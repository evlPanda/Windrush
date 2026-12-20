shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

// All fabric, battens and seams share the same rig-local deformation.
uniform vec4 sail_color : source_color = vec4(1.0);
uniform float twist = 0.0;
uniform float draft = 0.0;
uniform float sail_time = 0.0;

float chord_at(float height) {
	if (height < 0.46) {
		return mix(1.23, 1.845, clamp((height - 0.18) / 0.28, 0.0, 1.0));
	}
	if (height < 1.08) {
		return mix(1.845, 2.045, (height - 0.46) / 0.62);
	}
	if (height < 1.72) {
		return mix(2.045, 1.755, (height - 1.08) / 0.64);
	}
	if (height < 2.38) {
		return mix(1.755, 1.38, (height - 1.72) / 0.66);
	}
	if (height < 3.04) {
		return mix(1.38, 1.00, (height - 2.38) / 0.66);
	}
	if (height < 3.70) {
		return mix(1.00, 0.60, (height - 3.04) / 0.66);
	}
	return mix(0.60, 0.35, clamp((height - 3.70) / 0.67, 0.0, 1.0));
}

vec3 cloth_position(vec3 point) {
	float mast = point.y * 0.0526;
	float chord = chord_at(point.y);
	float along = point.z - mast;
	float fraction = clamp(along / chord, 0.0, 1.0);
	// The foil fills on the loaded side. The upper leech progressively opens;
	// the foot and clew stay at the boom's fixed attachment points.
	float belly = draft * chord * sin(fraction * 3.14159265) *
		(1.0 - smoothstep(2.90, 4.37, point.y));
	float angle = twist * smoothstep(1.35, 4.05, point.y);
	float flutter = sin(sail_time * 13.0 + point.y * 6.0) *
		abs(twist) * 0.045 * smoothstep(2.65, 4.05, point.y) *
		smoothstep(0.65, 1.0, fraction);
	float x = point.x + belly;
	return vec3(x * cos(angle) + along * sin(angle) + flutter,
		point.y, mast + along * cos(angle) - x * sin(angle));
}

void vertex() {
	vec3 at = cloth_position(VERTEX);
	// Transform normals using the local deformation's differential.
	vec3 dx = cloth_position(VERTEX + vec3(0.01, 0.0, 0.0)) - at;
	vec3 dy = cloth_position(VERTEX + vec3(0.0, 0.01, 0.0)) - at;
	vec3 dz = cloth_position(VERTEX + vec3(0.0, 0.0, 0.01)) - at;
	NORMAL = normalize(mat3(cross(dy, dz), cross(dz, dx), cross(dx, dy)) * NORMAL);
	VERTEX = at;
}

void fragment() {
	ALBEDO = sail_color.rgb;
	ALPHA = sail_color.a;
	ROUGHNESS = 0.68;
}
