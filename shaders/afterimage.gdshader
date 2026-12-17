shader_type canvas_item;
// What the flash burned into your eyes: a ghost of the frame it lit, as dark
// blots with a faint green-violet rim, drifting and fading as sight returns.
uniform float strength = 1.0;
uniform float wobble = 0.0;

float luma(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }

void fragment() {
	vec2 px = 1.0 / vec2(textureSize(TEXTURE, 0));
	vec2 uv = UV + vec2(sin(wobble * 0.7 + UV.y * 5.0), cos(wobble * 0.5 + UV.x * 4.0)) * px * 1.5;
	float l = 0.0;
	float n = 0.0;
	for (int i = -2; i <= 2; i++) {
		for (int j = -2; j <= 2; j++) {
			l += luma(texture(TEXTURE, uv + vec2(float(i), float(j)) * px * 1.6).rgb);
			n += 1.0;
		}
	}
	l /= n;
	float lx = luma(texture(TEXTURE, uv + vec2(px.x * 2.5, 0.0)).rgb) - luma(texture(TEXTURE, uv - vec2(px.x * 2.5, 0.0)).rgb);
	float ly = luma(texture(TEXTURE, uv + vec2(0.0, px.y * 2.5)).rgb) - luma(texture(TEXTURE, uv - vec2(0.0, px.y * 2.5)).rgb);
	float edge = clamp(length(vec2(lx, ly)) * 3.0, 0.0, 1.0);
	float lit = smoothstep(0.12, 0.5, l);
	vec3 blot = vec3(0.02, 0.0, 0.05);
	vec3 rim = vec3(0.35, 0.8, 0.55);
	vec3 col = mix(blot, rim, edge * 0.8);
	float a = strength * clamp(lit * 0.55 + edge * 0.75, 0.0, 0.9);
	a *= 1.0 - smoothstep(0.6, 0.78, UV.y) * smoothstep(0.4, 0.6, UV.x);   // not the hand and torch
	COLOR = vec4(col, a);
}
