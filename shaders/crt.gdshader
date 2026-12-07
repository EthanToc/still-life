// CRT screen: the 320x180 game image drawn at window resolution through a
// curved glass tube. Sharp-but-soft pixels, scanlines, an aperture grille,
// a faint colour fringe, vignette, grain and a slow rolling band.
shader_type canvas_item;

uniform float enabled = 1.0;
uniform float curve = 0.0;
uniform float scan = 0.55;      // how dark the gap between lines is
uniform float grille = 0.0;     // aperture grille (off: it read as diagonal moire)
uniform float fringe = 0.0;     // chromatic offset (off)
uniform float vignette = 0.32;
uniform float grain = 0.0;
uniform vec2 out_px = vec2(1280.0, 720.0); // size drawn on screen, in pixels
uniform float out_top = 0.0;               // its top edge, in window pixels
// chase mock (scripts/chase_fx.gd). All shifts are whole game pixels and
// only move the picture sideways: scanlines are drawn after, in screen
// pixels, so they stay put.
uniform float jitter_px = 0.0;   // whole-frame sideways shift, game px
uniform float tear_amt = 0.0;    // tracking tear: max sideways shift, game px
uniform float tear_y = 0.5;      // tear band centre (0 top .. 1 bottom)
uniform float tear_h = 0.08;     // tear band height
uniform float smear = 0.0;       // turn smear length, game px (signed)
uniform float close_in = 0.0;    // dark edges closing in, 0..1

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

// sideways displacement for this game row (jitter + tape tracking tear)
float chase_shift(vec2 uv, vec2 res) {
	float row = (floor(uv.y * res.y) + 0.5) / res.y;
	float sh = jitter_px;
	if (tear_amt > 0.0) {
		float d = (row - (tear_y - tear_h * 0.5)) / tear_h;   // 0 top .. 1 bottom of band
		if (d >= 0.0 && d <= 1.0) {
			// a tape tracking tear: the top of the band is dragged furthest
			// and it eases back toward the bottom, with a slight wave
			sh += floor(tear_amt * pow(1.0 - d, 1.6) * (0.8 + 0.2 * sin(d * 9.0)) + 0.5);
		}
	}
	return sh / res.x;
}

float tear_dim(vec2 uv) {
	if (tear_amt <= 0.0) return 1.0;
	float d = (uv.y - (tear_y - tear_h * 0.5)) / tear_h;
	return (d >= 0.0 && d <= 1.0) ? 0.82 : 1.0;
}

vec3 chase_close(vec3 col, vec2 c) {
	if (close_in <= 0.0) return col;
	float r = length(c * vec2(1.25, 1.0));
	float k = smoothstep(0.62 - close_in * 0.38, 0.95 - close_in * 0.3, r);
	return col * (1.0 - k * min(close_in * 1.15, 0.97));
}

void fragment() {
	vec2 res = 1.0 / TEXTURE_PIXEL_SIZE;
	if (enabled < 0.5) {
		vec2 uv0 = UV;
		uv0.x += chase_shift(uv0, res);
		vec3 col0 = texture(TEXTURE, uv0).rgb;
		if (abs(smear) > 0.5) {
			for (int k = 1; k <= 3; k++) {
				col0 += texture(TEXTURE, uv0 - vec2(smear * float(k) / 3.0 / res.x, 0.0)).rgb;
			}
			col0 *= 0.25;
		}
		col0 *= tear_dim(UV);
		COLOR = vec4(chase_close(col0, UV - 0.5), 1.0);
	} else {
		vec2 c = UV - 0.5;
		float r2 = dot(c, c);
		vec2 uv = 0.5 + c * (1.0 + curve * r2 * 4.0) / (1.0 + curve);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			COLOR = vec4(0.0, 0.0, 0.0, 1.0);
		} else {
			vec2 off = (uv - 0.5) * fringe * 2.0;
			vec2 uvs = uv;
			uvs.x += chase_shift(uv, res);
			vec3 col;
			col.r = tap(TEXTURE, uvs + off, res).r;
			col.g = tap(TEXTURE, uvs, res).g;
			col.b = tap(TEXTURE, uvs - off, res).b;
			if (abs(smear) > 0.5) {
				// fast turn: a short sideways smear trailing the motion
				for (int k = 1; k <= 3; k++) {
					col += tap(TEXTURE, uvs - vec2(smear * float(k) / 3.0 / res.x, 0.0), res);
				}
				col *= 0.25;
			}
			col *= tear_dim(uv);
			// scanlines: fixed dark lines in real screen pixels, one under
			// each game row (the screen is scaled by a whole number, so they
			// line up exactly and never crawl)
			float lum = dot(col, vec3(0.3, 0.59, 0.11));
			float rowpx = out_px.y / res.y;
			float fy = mod(FRAGCOORD.y - out_top, rowpx) / rowpx;
			float gap = step(0.6, fy);
			col *= mix(1.0, 1.0 - scan, gap) * (1.0 + scan * 0.25);
			// aperture grille in real screen pixels
			float gx = mod(floor(FRAGCOORD.x), 3.0);  // unused while grille = 0
			vec3 mask = vec3(gx == 0.0 ? 1.0 : 1.0 - grille, gx == 1.0 ? 1.0 : 1.0 - grille, gx == 2.0 ? 1.0 : 1.0 - grille);
			col *= mask * (1.0 + grille * 0.6);
 			// a little grain (no rolling band or flicker)
			col += (rnd(floor(FRAGCOORD.xy / 2.0) + floor(TIME * 24.0)) - 0.5) * grain * (0.35 + lum);
			// vignette and the dark rim of the tube
			col *= 1.0 - vignette * smoothstep(0.08, 0.55, r2 * 1.6);
			col = chase_close(col, c);
			vec2 e = min(uv, 1.0 - uv) * res / 6.0;
			col *= clamp(min(e.x, e.y * 1.6), 0.0, 1.0);
			COLOR = vec4(max(col, 0.0), 1.0);
		}
	}
}
