// CRT screen: the 320x180 game image drawn at window resolution through a
// curved glass tube. Sharp-but-soft pixels, scanlines, an aperture grille,
// a faint colour fringe, vignette, grain and a slow rolling band.
shader_type canvas_item;

uniform float enabled = 1.0;
uniform float curve = 0.07;
uniform float scan = 0.38;      // scanline depth
uniform float grille = 0.12;    // aperture grille depth
uniform float fringe = 0.0022;  // chromatic offset at the edges
uniform float vignette = 0.32;
uniform float grain = 0.035;
uniform vec2 out_px = vec2(1280.0, 720.0); // size drawn on screen, in pixels

float rnd(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 tap(sampler2D tex, vec2 uv, vec2 res) {
	// sharp bilinear: crisp pixel blocks with a one-sub-pixel soft edge
	vec2 p = uv * res;
	vec2 f = fract(p) - 0.5;
	vec2 scale = out_px / res;
	f = clamp(f * scale, -0.5, 0.5);
	return texture(tex, (floor(p) + 0.5 + f) / res).rgb;
}

void fragment() {
	vec2 res = 1.0 / TEXTURE_PIXEL_SIZE;
	if (enabled < 0.5) {
		COLOR = vec4(texture(TEXTURE, UV).rgb, 1.0);
	} else {
		vec2 c = UV - 0.5;
		float r2 = dot(c, c);
		vec2 uv = 0.5 + c * (1.0 + curve * r2 * 4.0) / (1.0 + curve);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			COLOR = vec4(0.0, 0.0, 0.0, 1.0);
		} else {
			vec2 off = (uv - 0.5) * fringe * 2.0;
			vec3 col;
			col.r = tap(TEXTURE, uv + off, res).r;
			col.g = tap(TEXTURE, uv, res).g;
			col.b = tap(TEXTURE, uv - off, res).b;
			// scanlines: each game row is a beam, brighter in the middle;
			// bright rows bloom wider so highlights don't dim
			float fy = fract(uv.y * res.y);
			float lum = dot(col, vec3(0.3, 0.59, 0.11));
			float w = mix(1.0, 0.55, clamp(lum * 1.4, 0.0, 1.0));
			float beam = exp(-pow((fy - 0.5) * 2.0 * w * 1.6, 2.0));
			col *= mix(1.0 - scan, 1.0, beam) * (1.0 + scan * 0.45);
			// aperture grille in real screen pixels
			float gx = mod(floor(FRAGCOORD.x), 3.0);
			vec3 mask = vec3(gx == 0.0 ? 1.0 : 1.0 - grille, gx == 1.0 ? 1.0 : 1.0 - grille, gx == 2.0 ? 1.0 : 1.0 - grille);
			col *= mask * (1.0 + grille * 0.6);
			// rolling band, flicker, grain
			float band = smoothstep(0.0, 0.08, abs(fract(uv.y * 0.6 - TIME * 0.05) - 0.5) - 0.42);
			col *= 1.0 - 0.035 * (1.0 - band);
			col *= 1.0 + 0.012 * sin(TIME * 57.0);
			col += (rnd(floor(FRAGCOORD.xy / 2.0) + floor(TIME * 24.0)) - 0.5) * grain * (0.35 + lum);
			// vignette and the dark rim of the tube
			col *= 1.0 - vignette * smoothstep(0.08, 0.55, r2 * 1.6);
			vec2 e = min(uv, 1.0 - uv) * res / 6.0;
			col *= clamp(min(e.x, e.y * 1.6), 0.0, 1.0);
			COLOR = vec4(max(col, 0.0), 1.0);
		}
	}
}
