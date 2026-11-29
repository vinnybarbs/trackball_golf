shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// Trees, shrubs and grass tufts. Colour comes from vertex colours (baked
// shading) times the per-instance tint. Tops sway gently in the wind.

uniform float sway = 0.05;
uniform float sway_speed = 1.3;
uniform vec2 wind_dir = vec2(1.0, 0.0);

varying vec3 v_color;

void vertex() {
	v_color = COLOR.rgb;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = origin.x * 0.31 + origin.z * 0.17;
	float h = max(VERTEX.y, 0.0);
	float s = sin(TIME * sway_speed + phase) * sway * h;
	VERTEX.xz += wind_dir * s;
}

void fragment() {
	ALBEDO = v_color;
	ROUGHNESS = 1.0;
}
