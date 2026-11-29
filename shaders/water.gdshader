shader_type spatial;
render_mode diffuse_lambert;

uniform vec3 deep_color : source_color = vec3(0.08, 0.24, 0.3);
uniform vec3 shallow_color : source_color = vec3(0.2, 0.45, 0.48);
uniform vec3 sky_tint : source_color = vec3(0.65, 0.78, 0.9);

varying vec3 world_pos;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float waves(vec2 p) {
	return vnoise(p * 0.9 + vec2(TIME * 0.35, TIME * 0.2)) * 0.6
		+ vnoise(p * 2.1 - vec2(TIME * 0.25, TIME * 0.45)) * 0.4;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float e = 0.15;
	float h = waves(p);
	vec3 n = normalize(vec3(waves(p + vec2(e, 0.0)) - h, 0.6 * e * 4.0, waves(p + vec2(0.0, e)) - h));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(mix(deep_color, shallow_color, h * 0.5), sky_tint, fres * 0.7);
	ROUGHNESS = 0.08;
	SPECULAR = 0.7;
}
