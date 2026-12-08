// Old paper for the menus and the notes you find (scripts/ui/paper_art.gd):
// a base colour with fibres and mottling, yellowed and darker towards the
// edges, foxing spots, and optionally ruled lines with a margin, graph
// squares, fold creases, a coffee ring, a torn edge, and a printed
// photograph-style emulsion. Everything is in the sheet's own units (`size`,
// in game pixels), so it looks the same at any window size; the detail is
// drawn at window resolution, so it stays fine.
shader_type canvas_item;

uniform vec2 size = vec2(240.0, 160.0);
uniform vec4 base : source_color = vec4(0.86, 0.82, 0.71, 1.0);
uniform float seed = 1.0;
uniform float fibre = 1.0;        // fibres and mottling
uniform float age = 0.5;          // yellowing and dark edges
uniform float foxing = 0.5;       // brown age spots
uniform float rule = 0.0;         // ruled line spacing (0 = none)
uniform float rule_top = 14.0;    // first ruled line
uniform vec4 rule_col : source_color = vec4(0.45, 0.58, 0.72, 0.55);
uniform float margin = 0.0;       // red margin line x (0 = none)
uniform float grid = 0.0;         // graph squares (0 = none)
uniform float folds_x = 0.0;      // creases across: 1 = folded in half, 2 = in three...
uniform float folds_y = 0.0;
uniform float ring = 0.0;         // a coffee cup ring
uniform vec2 ring_at = vec2(0.75, 0.7);
uniform float torn = 0.0;         // the bottom edge torn away
uniform float spine = 0.0;        // shade of a book's gutter at x = 0 (+) or x = size.x (-)

float h21(vec2 p) {
	return fract(sin(dot(p + seed * 17.13, vec2(12.9898, 78.233))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += vn(p) * a;
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec2 p = UV * size;
	vec3 c = base.rgb;
	// mottling and long fibres
	float m = fbm(p * 0.09);
	c *= 1.0 + (m - 0.5) * 0.12 * fibre;
	float fib = vn(vec2(p.x * 0.9, p.y * 7.0)) * vn(vec2(p.x * 6.0, p.y * 0.7));
	c *= 1.0 - smoothstep(0.55, 0.9, fib) * 0.06 * fibre;
	c *= 1.0 + (h21(floor(p * 4.0)) - 0.5) * 0.035 * fibre;
	// yellowed and dark towards the edges
	vec2 e = min(p, size - p);
	float edge = min(e.x, e.y);
	float yel = (1.0 - smoothstep(0.0, 22.0, edge)) * age;
	yel += (fbm(p * 0.04 + 3.0) - 0.4) * 0.5 * age;
	c = mix(c, c * vec3(0.93, 0.8, 0.58), clamp(yel, 0.0, 1.0) * 0.6);
	c *= 1.0 - (1.0 - smoothstep(0.0, 3.0, edge)) * 0.18 * age;
	// foxing: small brown spots
	vec2 cell = floor(p / 9.0);
	float r = h21(cell + 7.7);
	if (r > 1.0 - 0.07 * foxing) {
		vec2 cp = (cell + vec2(h21(cell + 1.1), h21(cell + 2.2))) * 9.0;
		float d = length(p - cp) / (0.6 + h21(cell + 3.3) * 1.8);
		c = mix(c, c * vec3(0.78, 0.6, 0.42), (1.0 - smoothstep(0.4, 1.0, d)) * 0.7);
	}
	// graph squares
	if (grid > 0.0) {
		vec2 g = abs(fract(p / grid + 0.5) - 0.5) * grid;
		float gl = 1.0 - smoothstep(0.0, 0.35, min(g.x, g.y));
		c = mix(c, vec3(0.45, 0.62, 0.62), gl * 0.35);
	}
	// ruled lines and margin
	if (rule > 0.0 && p.y > rule_top - rule * 0.5) {
		float ry = abs(fract((p.y - rule_top) / rule + 0.5) - 0.5) * rule;
		float wob = (vn(vec2(p.x * 0.05, floor((p.y - rule_top) / rule))) - 0.5) * 0.2;
		c = mix(c, rule_col.rgb, (1.0 - smoothstep(0.0, 0.3, abs(ry + wob))) * rule_col.a);
	}
	if (margin > 0.0) {
		c = mix(c, vec3(0.75, 0.3, 0.28), (1.0 - smoothstep(0.0, 0.35, abs(p.x - margin))) * 0.55);
	}
	// fold creases: a light ridge beside a dark valley
	for (int i = 1; i <= 3; i++) {
		if (float(i) <= folds_x) {
			float fx = size.x * float(i) / (folds_x + 1.0) + (h21(vec2(float(i), 9.0)) - 0.5) * 3.0;
			float d = p.x - fx;
			c *= 1.0 - exp(-d * d * 1.5) * 0.12 + exp(-(d - 0.8) * (d - 0.8) * 1.5) * 0.06;
			c *= 1.0 - exp(-abs(d) * 0.25) * 0.03;
		}
		if (float(i) <= folds_y) {
			float fy = size.y * float(i) / (folds_y + 1.0) + (h21(vec2(9.0, float(i))) - 0.5) * 3.0;
			float d = p.y - fy;
			c *= 1.0 - exp(-d * d * 1.5) * 0.12 + exp(-(d - 0.8) * (d - 0.8) * 1.5) * 0.06;
			c *= 1.0 - exp(-abs(d) * 0.25) * 0.03;
		}
	}
	// a coffee ring
	if (ring > 0.0) {
		vec2 rc = ring_at * size;
		float d = length(p - rc);
		float band = exp(-pow((d - 17.0) / 0.9, 2.0)) + 0.35 * exp(-pow((d - 15.5) / 2.5, 2.0));
		band *= 0.6 + 0.4 * vn(vec2(atan(p.y - rc.y, p.x - rc.x) * 6.0, 1.0));
		c = mix(c, c * vec3(0.7, 0.52, 0.34), clamp(band, 0.0, 1.0) * 0.45 * ring);
	}
	// a book's gutter
	if (spine != 0.0) {
		float gx = spine > 0.0 ? p.x : size.x - p.x;
		c *= 1.0 - (1.0 - smoothstep(0.0, 18.0, gx)) * 0.35 * abs(spine);
	}
	float a = 1.0;
	// torn away along the bottom: a ragged edge with a lighter rim of fibres
	if (torn > 0.0) {
		float y = size.y - 3.0 - fbm(vec2(p.x * 0.25, seed)) * 6.0 * torn;
		a = 1.0 - smoothstep(y - 0.25, y + 0.25, p.y);
		c = mix(c, vec3(0.95, 0.93, 0.86), smoothstep(y - 1.3, y, p.y) * 0.5);
	}
	COLOR = vec4(c, a * base.a);
}
