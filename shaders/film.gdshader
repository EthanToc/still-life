// Old film: the 320x180 game image drawn at window resolution as if it were
// a print of a worn 1950s reel. Graded (faded, cold shadows, warm highlights),
// with grain that changes every frame at 24 fps, soft lens edges, a vignette,
// highlight halation, a slight exposure flicker and the odd fleck of dust or
// hairline scratch. No scanlines, no curvature (Ethan dropped the CRT).
shader_type canvas_item;

uniform float strength = 1.0;     // 0 = the raw game image, 1 = full film look
uniform float grain = 0.1;      // grain amount
uniform float vignette = 0.42;
uniform float edge_blur = 1.0;    // soft lens towards the corners
uniform float halation = 0.35;    // warm glow round bright things (the torch)
uniform float bloom = 4.0;        // a few pixels of glow round tiny bright points (eyeshine)
uniform float flicker = 0.025;    // exposure flicker
uniform float dirt = 1.0;         // dust flecks and scratches (0 = none)
uniform float fade = 0.45;        // 0 = punchy colour, 1 = old faded print
uniform vec2 out_px = vec2(1280.0, 720.0); // size drawn on screen, in pixels
// chase mock (scripts/chase_fx.gd). Shifts are whole game pixels.
uniform float jitter_px = 0.0;   // whole-frame sideways shift, game px
uniform float tear_amt = 0.0;    // tape-style tear: max sideways shift, game px
uniform float tear_y = 0.5;      // tear band centre (0 top .. 1 bottom)
uniform float tear_h = 0.08;     // tear band height
uniform float smear = 0.0;       // turn smear length, game px (signed)
uniform float close_in = 0.0;    // dark edges closing in, 0..1
uniform float fear_pulse = 0.0;  // heartbeat: the edges darken with each beat, 0..1 (scripts/immersion.gd)
uniform float fear_narrow = 0.0; // sight narrowing while it hunts you, 0..1
uniform sampler2D ui_tex : filter_linear;  // menus and papers, sharp, laid over the game (screen.gd)
uniform float color_levels = 0.0; // > 0: limited colour depth, this many levels per channel, ordered dither (PS1 look)
uniform float lens_radius = 1.0;  // > 1: the lens blur reaches further towards the corners
uniform float frame_lock = -1.0;  // dev: >= 0 freezes grain and flicker on one film frame (for measuring)
uniform float gamma = 1.0;       // player brightness (GameSettings.brightness)

const float BAY[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float rnd(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rnd(i), rnd(i + vec2(1.0, 0.0)), f.x),
		mix(rnd(i + vec2(0.0, 1.0)), rnd(i + vec2(1.0, 1.0)), f.x), f.y);
}

// sideways displacement for this game row (jitter + tear)
float chase_shift(vec2 uv, vec2 res) {
	float row = (floor(uv.y * res.y) + 0.5) / res.y;
	float sh = jitter_px;
	if (tear_amt > 0.0) {
		float d = (row - (tear_y - tear_h * 0.5)) / tear_h;
		if (d >= 0.0 && d <= 1.0) {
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

vec3 grade(vec3 c) {
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	// faded print: colour drained, a touch of toe so blacks stay deep
	c = mix(c, vec3(l), 0.32 * fade + 0.1);
	// cold, blue-green shadows; warm, creamy highlights
	vec3 cold = vec3(0.86, 0.98, 1.08);
	vec3 warm = vec3(1.06, 1.0, 0.86);
	c *= mix(cold, warm, smoothstep(0.08, 0.6, l));
	// the print's base: blacks lift a hair (dark teal), whites roll off
	c = c * (1.0 - 0.1 * fade) + vec3(0.008, 0.012, 0.014) * fade;
	c = c / (1.0 + c * 0.18);
	return c;
}

void fragment() {
	vec2 res = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 uv = UV;
	uv.x += chase_shift(uv, res);
	vec3 col = texture(TEXTURE, uv).rgb;
	if (abs(smear) > 0.5) {
		for (int k = 1; k <= 3; k++) {
			col += texture(TEXTURE, uv - vec2(smear * float(k) / 3.0 / res.x, 0.0)).rgb;
		}
		col *= 0.25;
	}
	col *= tear_dim(UV);
	vec3 raw = col;
	vec2 c = UV - 0.5;
	float r2 = dot(c * vec2(1.25, 1.0), c * vec2(1.25, 1.0));
	// 24 frames a second, whatever the game runs at
	float frame = frame_lock >= 0.0 ? frame_lock : floor(TIME * 24.0);

	// soft lens edges + halation, from a small blur round this pixel
	vec2 px = 1.0 / res;
	vec2 bpx = px * mix(1.0, lens_radius, smoothstep(0.1, 0.4, r2));
	vec3 blur = vec3(0.0);
	blur += texture(TEXTURE, uv + vec2(1.0, 0.0) * bpx).rgb;
	blur += texture(TEXTURE, uv - vec2(1.0, 0.0) * bpx).rgb;
	blur += texture(TEXTURE, uv + vec2(0.0, 1.0) * bpx).rgb;
	blur += texture(TEXTURE, uv - vec2(0.0, 1.0) * bpx).rgb;
	blur += texture(TEXTURE, uv + vec2(2.0, 2.0) * bpx).rgb;
	blur += texture(TEXTURE, uv - vec2(2.0, 2.0) * bpx).rgb;
	blur += texture(TEXTURE, uv + vec2(2.0, -2.0) * bpx).rgb;
	blur += texture(TEXTURE, uv - vec2(2.0, -2.0) * bpx).rgb;
	blur /= 8.0;
	col = mix(col, blur, clamp(edge_blur * smoothstep(0.12, 0.42, r2), 0.0, 1.0));
	vec3 hot = max(blur - 0.45, 0.0);
	col += hot * vec3(1.0, 0.45, 0.25) * halation;

	// bloom: tiny lights (the creature's eyes) spill a few pixels of glow,
	// the way bright points do on film. Only near-white points count.
	vec3 glow = vec3(0.0);
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			if (x == 0 && y == 0) continue;
			vec3 t = texture(TEXTURE, uv + vec2(float(x), float(y)) * px).rgb;
			float k = 1.0 / (1.0 + float(x * x + y * y) * 1.6);
			glow += max(t - 0.86, 0.0) * k;
		}
	}
	col += glow * bloom;
	// the player's brightness setting: lifts the darks, black stays black
	col = pow(max(col, vec3(0.0)), vec3(1.0 / gamma));
	// above 1.0 the blacks lift too, or a pitch-dark yard would stay black
	col += max(gamma - 1.0, 0.0) * 0.05;
	// the sharp layer (menus, papers) goes on before the grade and grain, so
	// it sits in the same old print as the game
	vec4 ui = texture(ui_tex, UV);
	col = mix(col, ui.rgb / max(ui.a, 0.001), ui.a);
	col = grade(col);
	if (color_levels > 0.0) {
		// limited colour depth, ordered-dithered on the game's own pixel grid
		ivec2 gc = ivec2(floor(UV * res));
		float bt = (BAY[(gc.x & 3) + (gc.y & 3) * 4] + 0.5) / 16.0;
		col = floor(col * (color_levels - 1.0) + bt) / (color_levels - 1.0);
	}
	// exposure breathes a little from frame to frame
	col *= 1.0 + (rnd(vec2(frame, 7.0)) - 0.5) * 2.0 * flicker;
	// vignette
	col *= 1.0 - vignette * smoothstep(0.05, 0.5, r2);
	// fear: a slow narrowing of the edges, and a dip with each heartbeat
	col *= 1.0 - (fear_narrow * 0.5 + fear_pulse * 0.22) * smoothstep(0.04, 0.34, r2);

	// grain: soft blobs about half a game pixel big, new every film frame,
	// strongest in the mid-tones, a whisper in the blacks
	vec2 gp = FRAGCOORD.xy / max(out_px.y / res.y * 0.5, 1.0);
	float g = vnoise(gp + rnd(vec2(frame, 1.3)) * 512.0) - 0.5;
	g += (vnoise(gp * 2.1 + rnd(vec2(frame, 2.9)) * 512.0) - 0.5) * 0.5;
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	col += g * grain * (0.18 + 1.6 * l * (1.0 - l));

	if (dirt > 0.0) {
		// dust: a few dark flecks, each on screen for one frame
		for (int k = 0; k < 3; k++) {
			float present = step(0.55, rnd(vec2(frame, float(k) * 3.7)));
			vec2 at = vec2(rnd(vec2(frame, float(k) + 0.31)), rnd(vec2(frame, float(k) + 0.77)));
			vec2 d = (UV - at) * vec2(res.x / res.y, 1.0);
			float sz = 0.002 + 0.004 * rnd(vec2(frame, float(k) + 9.1));
			float blob = smoothstep(sz, sz * 0.4, length(d * vec2(1.0, 1.0 + 2.0 * rnd(vec2(frame, float(k))))));
			col *= 1.0 - blob * present * 0.75 * dirt;
		}
		// a hairline scratch now and then, wandering a little
		float on = step(0.86, rnd(vec2(floor(frame / 6.0), 5.5)));
		float sx = rnd(vec2(floor(frame / 6.0), 8.8)) + sin(UV.y * 9.0 + frame * 0.7) * 0.003;
		float line = smoothstep(0.0009, 0.0, abs(UV.x - sx));
		col = mix(col, col * 0.6 + 0.03, line * on * 0.6 * dirt);
	}
	col = chase_close(col, c);
	col = mix(raw, col, strength);
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
