shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Procedural turf. Surface shapes are computed per pixel from the same numbers
// the ball physics uses (course.gd), so edges are crisp and always match play.

uniform vec2 centerline[8];
uniform int centerline_count = 0;
uniform float fairway_half = 17.0;
uniform float rough_half = 58.0;
uniform vec2 green_center;
uniform float green_radius = 15.0;
uniform float fringe_width = 2.0;
uniform vec4 bunkers[6];
uniform int bunker_count = 0;
uniform vec4 ponds[4];
uniform int pond_count = 0;
uniform vec2 tee_pos;
uniform vec4 bounds; // x0, z0, x1, z1

uniform vec3 rough_color : source_color = vec3(0.27, 0.43, 0.17);
uniform vec3 out_color : source_color = vec3(0.24, 0.38, 0.16);
uniform vec3 fairway_color : source_color = vec3(0.36, 0.6, 0.23);
uniform vec3 fringe_color : source_color = vec3(0.38, 0.62, 0.25);
uniform vec3 green_color : source_color = vec3(0.42, 0.68, 0.28);
uniform vec3 sand_color : source_color = vec3(0.76, 0.67, 0.49);
uniform vec3 mud_color : source_color = vec3(0.26, 0.24, 0.16);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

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
	return 0.5 * vnoise(p) + 0.3 * vnoise(p * 2.07 + 13.1) + 0.2 * vnoise(p * 4.13 + 7.7);
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	return length(p - (a + ab * t));
}

// 1 inside radius r, 0 outside, with an anti-aliased edge.
float inside(float d, float r, float e) {
	return 1.0 - smoothstep(r - e, r + e, d);
}

void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float detail = 1.0 - smoothstep(15.0, 90.0, dist);  // fine texture fades out to avoid shimmer

	float dc = 1e9;
	for (int i = 0; i < centerline_count - 1; i++) {
		dc = min(dc, seg_dist(p, centerline[i], centerline[i + 1]));
	}
	float e = max(fwidth(dc) * 0.75, 0.04);
	float dg = length(p - green_center);
	float eg = max(fwidth(dg) * 0.75, 0.03);

	float fairway = inside(dc, fairway_half, e);
	float outm = 1.0 - inside(dc, rough_half, e * 4.0);
	if (p.x < bounds.x || p.y < bounds.y || p.x > bounds.z || p.y > bounds.w) {
		outm = 1.0;
	}
	float fringe = inside(dg, green_radius + fringe_width, eg);
	float green = inside(dg, green_radius, eg);
	float tee = inside(length(p - tee_pos), 5.0, 0.05);

	float sand = 0.0;
	float lip = 0.0;
	for (int i = 0; i < bunker_count; i++) {
		float db = length(p - bunkers[i].xy);
		float r = bunkers[i].z;
		sand = max(sand, inside(db, r, max(fwidth(db), 0.03)));
		lip = max(lip, inside(db, r + 0.6, 0.15) * (1.0 - inside(db, r, 0.05)));
	}
	float mud = 0.0;
	for (int i = 0; i < pond_count; i++) {
		mud = max(mud, inside(length(p - ponds[i].xy), ponds[i].z + 0.8, 0.4));
	}

	// Rough: clumpy, uneven.
	float clump = fbm(p * 0.35);
	vec3 col = rough_color * (0.82 + 0.36 * clump);
	col = mix(col, out_color * (0.85 + 0.3 * fbm(p * 0.2)), outm);

	// Fairway: straight mowing bands across the hole, a little mottling.
	float band = smoothstep(0.42, 0.58, fract(p.y / 9.0));
	vec3 fw = fairway_color * (0.93 + 0.12 * band) * (0.94 + 0.12 * fbm(p * 0.5));
	col = mix(col, fw, max(fairway, tee));

	// Fringe collar, then the green with a fine diamond cut.
	col = mix(col, fringe_color * (0.95 + 0.08 * fbm(p * 0.8)), fringe);
	vec2 q = p - green_center;
	float diag1 = step(0.5, fract((q.x + q.y) / 5.0));
	float diag2 = step(0.5, fract((q.x - q.y) / 5.0));
	vec3 gr = green_color * (0.95 + 0.06 * diag1 + 0.04 * diag2);
	col = mix(col, gr, green);

	// Bunkers with a darker turf lip and grainy sand.
	col = mix(col, col * 0.7, lip);
	float grain = vnoise(p * 11.0) * detail;
	float ripple = sin(p.x * 3.1 + fbm(p * 0.7) * 6.0) * 0.5 + 0.5;
	vec3 sd = sand_color * (0.86 + 0.14 * fbm(p * 1.3) + 0.1 * grain + 0.05 * ripple * detail);
	col = mix(col, sd, sand);

	col = mix(col, mud_color, mud);

	// Close-up grass texture.
	float blades = vnoise(p * vec2(14.0, 3.5)) * 0.6 + vnoise(p * vec2(3.0, 16.0)) * 0.4;
	col *= 1.0 + (blades - 0.5) * 0.18 * detail * (1.0 - sand);

	ALBEDO = col;
	ROUGHNESS = 1.0;
}
