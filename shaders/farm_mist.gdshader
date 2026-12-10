// Ground mist: thin layers of drifting haze low over the yard, with holes
// where the buildings stand (never indoors). Faint by itself; it takes the
// torch beam and glows where the beam crosses it.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix;

uniform float night = 0.0;
uniform float scale = 0.18;
uniform vec2 drift = vec2(0.05, 0.02);
uniform float strength = 1.0;
uniform vec3 torch_pos = vec3(0.0);
uniform vec3 torch_dir = vec3(0.0, 0.0, -1.0);
uniform float torch_on = 0.0;
varying vec3 wp;

const vec4 HOLES[5] = vec4[5](
	vec4(-6.4, -17.6, 6.4, 0.4),     // house and rear wing
	vec4(5.9, -9.4, 18.4, -0.6),     // passage and garage
	vec4(-17.4, -12.4, -5.8, -3.6),  // greenhouse
	vec4(-6.4, -56.4, 6.4, -45.6),   // barn
	vec4(-2.0, 0.0, 2.0, 0.0));

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	for (int k = 0; k < 4; k++) {
		vec4 r = HOLES[k];
		if (wp.x > r.x && wp.x < r.z && wp.z > r.y && wp.z < r.w) discard;
	}
	vec2 p = wp.xz * scale + drift * TIME;
	float n = vnoise(p) * 0.6 + vnoise(p * 2.3 - drift * TIME * 1.5) * 0.4;
	float a = smoothstep(0.42, 0.85, n);
	float d = distance(wp, CAMERA_POSITION_WORLD);
	a *= smoothstep(1.0, 4.0, d) * (1.0 - smoothstep(22.0, 48.0, d));
	// the torch beam turns it to a lit haze
	vec3 to = wp - torch_pos;
	float td = length(to);
	float cone = smoothstep(0.86, 0.97, dot(normalize(to), torch_dir)) * torch_on;
	float lit = cone * (1.0 - smoothstep(3.0, 16.0, td));
	vec3 base = mix(vec3(0.5, 0.45, 0.42), vec3(0.1, 0.115, 0.15), night);
	ALBEDO = base + vec3(0.9, 0.85, 0.7) * lit * 0.55;
	ALPHA = clamp((a * 0.5 + lit * a * 0.45) * strength, 0.0, 0.8);
}
