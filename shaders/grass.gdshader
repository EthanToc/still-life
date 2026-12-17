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
global uniform float smooth_night;   // 1 = night vision without dither too
global uniform float smooth_light;   // 1 = smooth light, no ordered dither (Settings > Smooth light)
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

float dstep(float v, float b, float sm) {
	if (sm > 0.5) return v;   // smooth: no steps, no dither
	float f = fract(v);
	f = floor(f * 4.0 + 0.5) / 4.0;
	return floor(v) + step(b, f - 0.001) * step(0.001, f);
}

// Something standing in the grass bends the blades out and down around it,
// like real stems pressed aside: each blade swings about its root, so it
// keeps its length (no stretching), and the bend grows towards the tip.
vec3 bend(vec3 w, vec2 from, float a, float hw) {
	vec2 d = w.xz - from;
	float dist = length(d);
	vec2 away = dist > 0.001 ? d / dist : vec2(1.0, 0.0);
	return vec3(away.x, 0.0, away.y) * hw * sin(a) + vec3(0.0, hw * (cos(a) - 1.0), 0.0);
}

float push(vec3 w, vec4 p) {
	if (p.w <= 0.0) return 0.0;
	float dist = length(w.xz - p.xz);
	float f = (1.0 - smoothstep(0.4, 1.3, dist)) * p.w * step(abs(w.y - p.y), 1.6);
	// shiver: something is moving in there
	return f * (1.0 + sin(TIME * 7.0 + w.x * 5.0 + w.z * 3.0) * 0.05);
}

// Something moving through the stalks sets the ones around it shaking, well
// beyond the ones it actually parts: you can see it coming from across the
// field, and which way, when you can't see it. Tall corn shakes most.
vec3 wake(vec3 w, vec4 p, float hw, float k) {
	if (p.w <= 0.0) return vec3(0.0);
	float dist = length(w.xz - p.xz);
	float f = (1.0 - smoothstep(0.7, 4.2, dist)) * p.w * step(abs(w.y - p.y), 3.0);
	float ph = TIME * 10.5 + w.x * 4.1 + w.z * 3.3 + dist * 2.0;
	float tall = 0.45 + 0.55 * smoothstep(0.6, 2.2, hw);
	vec2 away = dist > 0.001 ? (w.xz - p.xz) / dist : vec2(1.0, 0.0);
	vec2 sway = vec2(sin(ph), cos(ph * 0.83)) * 0.5 + away * 0.45;
	return vec3(sway.x, 0.0, sway.y) * 0.17 * f * tall * k;
}

void vertex() {
	tip = UV.y;
	tone = COLOR.r;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// a blade close to the lens would fill the screen as a huge wedge: slim
	// it towards its middle line so it never looks wider than it would from
	// about 1.3 m away
	float cam_d = distance(w, CAMERA_POSITION_WORLD);
	float slim = clamp(cam_d / 1.3, 0.15, 1.0);
	vec3 side = normalize(vec3(-NORMAL.z, 0.0, NORMAL.x));
	VERTEX -= side * (COLOR.g * 2.0 - 1.0) * COLOR.b * 0.1 * (1.0 - slim);
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = pow(tip, 1.5);
	float hw = max(w.y - MODEL_MATRIX[3].y, 0.0);
	// a breath of wind, slow and small: the grass is mostly still
	vec3 o = vec3(sin(TIME * 0.9 + w.x * 0.6 + w.z * 0.4), 0.0, cos(TIME * 0.7 + w.z * 0.5)) * 0.035 * k;
	// tall corn rides the wind in slow gusts, heads leaning together
	float gust = smoothstep(1.3, 2.4, hw);
	float wave = 0.55 + 0.45 * sin(TIME * 0.45 - w.z * 0.12 + w.x * 0.08);
	o += vec3(sin(TIME * 1.1 + w.x * 0.3 + w.z * 0.2) * 0.5 + 0.7, 0.0, cos(TIME * 0.9 + w.z * 0.25) * 0.4) * 0.13 * gust * wave;
	// and nothing pokes into your eye: blades near the camera lean further
	// away, so up close you look over or between them, never through
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 root = MODEL_MATRIX[3].xyz;
	float near = 1.0 - smoothstep(0.5, 1.4, length(root.xz - cam.xz) + max(root.y - cam.y + 1.2, 0.0));
	float a = min(1.2 * push(w, grass_push_a) + 0.9 * near, 1.45);
	o += bend(w, grass_push_a.w > 0.0 ? grass_push_a.xz : cam.xz, a * tip, hw);
	o += wake(w, grass_push_b, hw, k);
	o += bend(w, grass_push_b.xz, 1.2 * tip * push(w, grass_push_b), hw);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * o;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// a blade right against the lens would smear across the whole screen:
	// leave out what is closer than the camera can focus
	if (distance(wpos, CAMERA_POSITION_WORLD) < 0.4) discard;
	vec3 col = mix(root_color, tip_color, smoothstep(0.0, 0.9, tip)) * (0.75 + 0.45 * tone);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	float moon = lum * dark_adapt * 0.26;
	moon *= 1.0 - smoothstep(1.5, 5.0, distance(wpos, CAMERA_POSITION_WORLD));
	vec2 cell = floor(vec2(wpos.x + wpos.z, wpos.y) / 0.0625);
	float mq = dstep(sqrt(max(moon, 0.0)) * 14.0, bayer4(cell), smooth_night) / 14.0;
	EMISSION = vec3(0.72, 0.78, 0.92) * mq * mq;
}

void light() {
	// blades are thin: light both faces the same
	float ndl = clamp(abs(dot(NORMAL, LIGHT)), 0.0, 1.0) * 0.7 + 0.3;
	vec3 c = LIGHT_COLOR * ATTENUATION * ndl / PI;
	float i = max(c.r, max(c.g, c.b));
	vec2 cell = floor(vec2(wpos.x + wpos.z, wpos.y) / 0.0625);
	float q = dstep(clamp(i, 0.0, 1.5) * light_levels, bayer4(cell), smooth_light) / light_levels;
	if (i > 0.0001) {
		DIFFUSE_LIGHT += c / i * q;
	}
}
