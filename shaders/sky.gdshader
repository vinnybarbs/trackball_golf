shader_type sky;

// Gradient sky, sun disc and drifting clouds. Cheap enough for the Vega 3.

uniform vec3 zenith_color : source_color = vec3(0.24, 0.47, 0.82);
uniform vec3 horizon_color : source_color = vec3(0.73, 0.83, 0.92);
uniform vec3 ground_color : source_color = vec3(0.27, 0.41, 0.2);
uniform vec3 cloud_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float cloud_cover = 0.45;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + 17.0;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, zenith_color, pow(up, 0.6));
	if (d.y < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-d.y * 6.0, 0.0, 1.0));
	}

	// Sun.
	vec3 sun_dir = LIGHT0_DIRECTION;
	float sd = max(dot(d, sun_dir), 0.0);
	col += vec3(1.0, 0.92, 0.75) * (pow(sd, 900.0) * 6.0 + pow(sd, 12.0) * 0.18);

	// Clouds on a flat layer above the course.
	if (d.y > 0.02 && !AT_CUBEMAP_PASS) {
		vec2 uv = d.xz / d.y * 0.6 + vec2(TIME * 0.004, TIME * 0.002);
		float c = fbm(uv * 2.0);
		float cover = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.25, c);
		float fade = smoothstep(0.02, 0.25, d.y);
		vec3 cc = cloud_color * (0.82 + 0.25 * fbm(uv * 4.0 + 3.0));
		col = mix(col, cc, cover * fade * 0.9);
	}
	COLOR = col;
}
