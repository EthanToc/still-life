// Tall winter grass: thin blades in clumps (scripts/grass.gd). Barely moves
// in the wind; parts and shivers around anything pushing through it (the
// player, the creature: global grass_push_a / grass_push_b, xyz + strength).
// Lit and dithered the same way as pixel_lit.gdshader, pinned to the world.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

uniform vec3 root_color : source_color = vec3(0.09, 0.11, 0.06);
uniform vec3 tip_color : source_color = vec3(0.44, 0.42, 0.25);
uniform float light_levels = 6.0;

global uniform float dark_adapt;
global uniform vec4 grass_push_a;
global uniform vec4 grass_push_b;

varying vec3 wpos;
varying float tip;
varying float tone;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float bayer4(vec2 c) {
	int x = int(mod(c.x, 4.0));
	int y = int(mod(c.y, 4.0));
	return (BAYER[x + y * 4] + 0.5) / 16.0;
}

float dstep(float v, float b) {
	float f = fract(v);
	f = floor(f * 4.0 + 0.5) / 4.0;
	return floor(v) + step(b, f - 0.001) * step(0.001, f);
}

vec3 push(vec3 w, vec4 p, float k, float h) {
	if (p.w <= 0.0) return vec3(0.0);
	vec2 d = w.xz - p.xz;
	float dist = length(d);
	float f = (1.0 - smoothstep(0.25, 1.15, dist)) * p.w * step(abs(w.y - p.y), 1.6);
	vec2 away = dist > 0.001 ? d / dist : vec2(1.0, 0.0);
	// shiver: something is moving in there
	float shiver = sin(TIME * 11.0 + w.x * 5.0 + w.z * 3.0) * 0.07;
	vec3 o = vec3(away.x, 0.0, away.y) * (0.5 + shiver) * f * k;
	o.y = -0.35 * f * k * h;
	return o;
}

void vertex() {
	tip = UV.y;
	tone = COLOR.r;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = pow(tip, 1.5);
	float h = VERTEX.y;
	// a breath of wind, slow and small: the grass is mostly still
	vec3 o = vec3(sin(TIME * 0.9 + w.x * 0.6 + w.z * 0.4), 0.0, cos(TIME * 0.7 + w.z * 0.5)) * 0.035 * k;
	o += push(w, grass_push_a, k, h);
	o += push(w, grass_push_b, k, h);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * o;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = mix(root_color, tip_color, smoothstep(0.0, 0.9, tip)) * (0.75 + 0.45 * tone);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	float moon = lum * dark_adapt * 0.26;
	moon *= 1.0 - smoothstep(1.5, 5.0, distance(wpos, CAMERA_POSITION_WORLD));
	vec2 cell = floor(vec2(wpos.x + wpos.z, wpos.y) / 0.0625);
	float mq = dstep(sqrt(max(moon, 0.0)) * 14.0, bayer4(cell)) / 14.0;
	EMISSION = vec3(0.72, 0.78, 0.92) * mq * mq;
}

void light() {
	// blades are thin: light both faces the same
	float ndl = clamp(abs(dot(NORMAL, LIGHT)), 0.0, 1.0) * 0.7 + 0.3;
	vec3 c = LIGHT_COLOR * ATTENUATION * ndl / PI;
	float i = max(c.r, max(c.g, c.b));
	vec2 cell = floor(vec2(wpos.x + wpos.z, wpos.y) / 0.0625);
	float q = dstep(clamp(i, 0.0, 1.5) * light_levels, bayer4(cell)) / light_levels;
	if (i > 0.0001) {
		DIFFUSE_LIGHT += c / i * q;
	}
}
