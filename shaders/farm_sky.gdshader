// The night sky behind the farm: a dim glow along the horizon fading up to
// black, so the tree line, the hedge tops and the barn read as silhouettes.
// Unlit and unfogged; `night` 0 dusk .. 1 full night.
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;

uniform float night = 0.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = clamp(wp.y / 55.0, 0.0, 1.0);
	vec3 horizon = mix(vec3(0.42, 0.3, 0.3), vec3(0.085, 0.1, 0.15), night);
	vec3 top = mix(vec3(0.12, 0.1, 0.14), vec3(0.012, 0.012, 0.02), night);
	vec3 col = mix(horizon, top, pow(h, 0.55));
	// a paler patch where the moon is, north-east, behind cloud
	vec2 dir = normalize(wp.xz + vec2(0.001));
	float moon = pow(max(dot(dir, normalize(vec2(0.6, -0.8))), 0.0), 6.0) * (1.0 - h) * 0.5;
	col += vec3(0.05, 0.06, 0.08) * moon * night;
	ALBEDO = col;
}
