// Pixel surface: colour pattern and light dither are both computed in the
// mesh's OWN object space, so texels and dither stick to the object instead
// of crawling across the screen. No outlines. Light is quantised to a few
// levels with a 4x4 Bayer pattern in the falloff; no light means true black.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec3 base_color : source_color = vec3(0.5);
uniform vec3 alt_color : source_color = vec3(0.4);
// 0 speckle, 1 planks, 2 wallpaper stripes, 3 tiles, 4 flesh, 5 fabric weave
uniform int pattern = 0;
uniform float texel_size = 0.0625; // metres per texel (16 texels per metre)
uniform float light_levels = 6.0;
// CC0 photo detail (art/cc0/tex, see scripts/cc0.gd): grey around 0.5 that
// multiplies the material's own colour, one tile every `detail_m` metres.
// 0 = none, the pattern above is drawn instead.
uniform sampler2D detail : filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform float detail_m = 0.0;
uniform float detail_turn = 0.0;   // 1 = turned a quarter, for board direction

// Mimic controls. A mimic's disguise faces `mimic_face` (world space).
// Everything behind the cut plane is hide/flesh, so the prop only reads
// correctly from the front.
uniform float is_mimic = 0.0;
uniform vec3 mimic_origin = vec3(0.0);
uniform vec3 mimic_face = vec3(0.0, 0.0, 1.0);
uniform float flesh_cut = -0.02;
uniform float flesh_all = 0.0;   // 1 = fully exposed
// 0..1: the hide's colour drains away in blotches (0 = all disguise)
uniform float flesh_mix = 0.0;
// pattern pinned to the world, so a hide pressed on a wall lines up with it
uniform float world_tex = 0.0;
uniform vec3 tex_offset = vec3(0.0);
uniform float pulse = 0.0;       // breathing, 0..1
// 1 on the creature's sculpted, skinned body: its texture is pinned to where
// each vertex was modelled (UV, UV2: see tools/blender/build_creature.py
// cavity()), and its creases are darkened (COLOR.r)
uniform float sculpt = 0.0;
uniform vec3 flesh_color : source_color = vec3(0.5, 0.43, 0.4);
uniform vec3 flesh_dark : source_color = vec3(0.17, 0.1, 0.1);
uniform vec3 hide_grey : source_color = vec3(0.47, 0.45, 0.44);
// > 0 on the creature's eyes: they throw the torch back like a cat's
uniform float eyeshine = 0.0;
uniform vec3 eye_fwd = vec3(0.0, 0.0, 1.0);   // where its head faces (world)

// 0 = your eyes are set for the flashlight (everything else is black),
// 1 = adjusted to the dark (faint grey moonlight, no colour).
global uniform float dark_adapt;
global uniform float smooth_night;   // 1 = night vision without dither too
global uniform float smooth_light;   // 1 = smooth light, no ordered dither (Settings > Smooth light)
// PS1 look (scripts/looks.gd sets these from GameSettings)
global uniform float ps1;            // 1 = vertices snap to whole pixels, textures warp affine
global uniform float ps1_snap;       // snap grid in screen pixels
global uniform float ps1_affine;     // 0 = perspective-correct texturing, 1 = fully affine
global uniform float fog_end;        // > 0: surfaces sink into black by this distance (m)
// tight torch
global uniform float torch_cone;     // beam half-angle in degrees
global uniform float torch_fall;     // > 0: the torch's light is gone by this distance (m)
// dither only where the light gives out, and on the creature's dim parts
global uniform float edge_dither;
// the creature's hide matches the thing it copies (matte, dark, tells only up close)
global uniform float skin_match;
// the torch, in world space (scripts/looks.gd keeps these up to date);
// light() knows the torch's light because it comes from flash_pos.
global uniform vec3 flash_pos;
global uniform vec3 flash_dir;
global uniform vec3 flash_up;

varying vec3 opos;
varying vec3 onrm;
varying vec3 tnrm;   // picks the face the texture is projected from
varying float crease;
varying vec3 wpos;
varying vec4 aff;     // texture position * w, and w: gives affine (PS1) interpolation
varying vec3 tpos;    // the texture position actually used (perspective-correct or affine)
varying float fdist;  // distance from the eye
// texels per screen pixel, rounded up to a power of two. Far away a texel is
// smaller than a pixel, so the dither and speckle use coarser cells (still
// pinned to the object, like mipmaps) instead of aliasing into a swimming grid.
varying float lod;
// the same for the light dither, but it may also go FINER than a texel up
// close, so shading never turns into big chunky checker blocks
varying float dlod;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec2 face_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	if (a.x >= a.y && a.x >= a.z) return p.zy;
	if (a.y >= a.z) return p.xz;
	return p.xy;
}

// Ordered dither step with the coverage rounded to quarters: between two
// levels a surface is 0, 25, 50 or 75% the brighter one, never a sparse
// grid of lone dots (those read as specks and glistened, Ethan 2026-12-07).
float dstep(float v, float b, float sm) {
	if (sm > 0.5) return v;   // smooth: no steps, no dither
	float f = fract(v);
	f = floor(f * 4.0 + 0.5) / 4.0;
	return floor(v) + step(b, f - 0.001) * step(0.001, f);
}

float bayer4(vec2 c) {
	int x = int(mod(c.x, 4.0));
	int y = int(mod(c.y, 4.0));
	return (BAYER[x + y * 4] + 0.5) / 16.0;
}

vec3 flesh(vec2 cell) {
	float n = vnoise(cell * 0.18) * 0.65 + vnoise(cell * 0.5) * 0.35;
	vec3 c = mix(flesh_dark, flesh_color, smoothstep(0.25, 0.8, n));
	// dark veins along noise ridges
	float v = abs(vnoise(cell * 0.12 + 7.0) - 0.5);
	c = mix(c, flesh_dark * 0.7, step(v, 0.035));
	// fat/pustule specks
	c = mix(c, vec3(0.78, 0.68, 0.55), step(0.965, hash(cell + 3.1)));
	return c * (0.9 + 0.2 * pulse);
}

void vertex() {
	// object space, but in metres: scaled meshes (the creature's limbs) keep
	// the same texel size as everything else
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	opos = VERTEX * sc;
	onrm = NORMAL;
	tnrm = NORMAL;
	crease = 1.0;
	if (sculpt > 0.5) {
		opos = vec3(UV.x, 1.0 - UV.y, UV2.x);
		tnrm = COLOR.g < 0.25 ? vec3(1.0, 0.0, 0.0) : (COLOR.g < 0.75 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
		crease = COLOR.r;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// POSITION is always written (a shader that writes it on any path loses
	// the default on the others)
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	aff = vec4(opos, 1.0);
	if (ps1 > 0.5) {
		aff = vec4(opos * clip.w, clip.w);
		if (clip.w > 0.1) {
			// snap to the pixel grid: the wobble of a PS1 mesh
			vec2 half_px = VIEWPORT_SIZE * 0.5 / ps1_snap;
			vec2 ndc = clip.xy / clip.w;
			ndc = floor(ndc * half_px + 0.5) / half_px;
			clip.xy = ndc * clip.w;
		}
	}
	POSITION = clip;
}

void fragment() {
	tpos = opos;
	if (ps1 > 0.5 && aff.w > 0.0) {
		tpos = mix(opos, aff.xyz / aff.w, ps1_affine);
	}
	fdist = distance(wpos, CAMERA_POSITION_WORLD);
	vec2 uv = face_uv(tpos, tnrm) / texel_size;
	if (world_tex > 0.5) {
		vec3 wp = wpos - tex_offset;
		uv = (abs(mimic_face.x) > 0.5 ? wp.zy : wp.xy) / texel_size;
	}
	vec2 cell = floor(uv);
	vec2 d = fwidth(uv);
	float px = max(max(d.x, d.y), 1e-4);
	lod = exp2(ceil(log2(max(px, 1.0))));
	// ceil, not round: a cell must never be smaller than a screen pixel, or
	// the pattern aliases and glistens as you move (Ethan, 2026-12-07)
	dlod = exp2(ceil(log2(clamp(px, 0.25, 64.0))));
	float h = hash(floor(cell / lod));
	vec3 col = base_color;
	// big, soft variation every surface gets: age, damp, sun-fading. Low
	// frequency, so it never aliases and needs no lod.
	float age = vnoise(cell * 0.035 + 31.0);
	// fine lines (seams, grout, stripes) fade into their average gradually
	// as they shrink below a couple of pixels, instead of all switching
	// off at one distance (Ethan saw a hard "blurry" line on the hall tiles)
	float far = smoothstep(1.2, 4.5, px);
	if (detail_m > 0.0 && pattern != 2) {
		vec2 at = uv * texel_size;
		if (detail_turn > 0.5) at = at.yx;
		col = mix(base_color, alt_color, 0.4) * texture(detail, at / detail_m).r * 2.0;
	} else if (pattern == 0) {
		col = mix(base_color, alt_color, step(0.72, h) * 0.8 + h * 0.15);
		col *= 0.9 + 0.2 * vnoise(cell * 0.07 + 3.0);
	} else if (pattern == 1) {
		// boards: each its own tone, butt joints, grain running along the
		// board, the odd dark knot
		float plank = floor(cell.x / 5.0);
		float seg = floor((cell.y + hash(vec2(plank, 1.0)) * 40.0) / 40.0);
		col = mix(base_color, alt_color, hash(vec2(plank, seg)) * 0.8);
		if (lod < 2.0) {
			float grain = vnoise(vec2(cell.x * 1.3 + plank * 17.0, cell.y * 0.07 + seg * 5.0));
			col *= 0.86 + 0.24 * grain;
			vec2 kc = vec2(plank, floor(cell.y / 14.0));
			if (hash(kc + 7.7) > 0.9) {
				vec2 kp = vec2(plank * 5.0 + 1.0 + floor(hash(kc) * 3.0), kc.y * 14.0 + 3.0 + floor(hash(kc + 1.0) * 8.0));
				float kd = length((cell - kp) * vec2(1.0, 0.6));
				col *= kd < 1.0 ? 0.55 : (kd < 2.2 ? 0.82 : 1.0);
			}
			// the joint at the end of each length of board
			if (mod(cell.y + hash(vec2(plank, 1.0)) * 40.0, 40.0) < 1.0) col *= 0.7;
		}
		// seams average out once they're thinner than a pixel
		col *= mix(mod(cell.x, 5.0) < 1.0 ? 0.6 : 1.0, 0.92, far);
		col *= 0.92 + 0.08 * h;
	} else if (pattern == 2) {
		// 1950s wallpaper: a broad stripe and, between, a small sprig
		// motif on a half-drop, printed slightly darker than the ground
		col = mix(mod(cell.x, 8.0) < 3.0 ? alt_color : base_color, mix(base_color, alt_color, 0.375), far);
		if (lod < 2.0) {
			vec2 t = vec2(mod(cell.x, 8.0), mod(cell.y + (mod(floor(cell.x / 8.0), 2.0) * 5.0), 10.0));
			bool sprig = (t.x == 5.0 && t.y >= 3.0 && t.y <= 6.0) || (t.y == 4.0 && (t.x == 4.0 || t.x == 6.0));
			bool bud = t.x == 5.0 && t.y == 2.0;
			if (sprig) col = mix(col, alt_color * 0.8, 0.7);
			if (bud) col = mix(col, vec3(0.5, 0.26, 0.22), 0.45);
			// the line between two drops of paper
			if (mod(cell.x, 24.0) < 1.0) col *= 0.88;
		}
		col *= 0.93 + 0.07 * h;
		// damp: tea-coloured blotches, darker at their edges
		float damp = smoothstep(0.6, 0.78, age);
		col = mix(col, col * vec3(0.86, 0.76, 0.58), damp * 0.7);
		col *= 1.0 - 0.15 * smoothstep(0.02, 0.0, abs(age - 0.64));
	} else if (pattern == 3) {
		bool grout = mod(cell.x, 6.0) < 1.0 || mod(cell.y, 6.0) < 1.0;
		vec2 tile = floor(cell / 6.0);
		col = grout ? alt_color * (0.75 + 0.3 * age) : base_color * (0.92 + 0.08 * hash(tile));
		// the odd cracked or chipped tile
		if (!grout && lod < 2.0 && hash(tile + 4.4) > 0.93) {
			vec2 lc = mod(cell, 6.0);
			if (abs(lc.x - lc.y - (hash(tile) * 2.0 - 1.0)) < 0.6) col *= 0.6;
		}
		col = mix(col, mix(base_color, alt_color, 0.3) * (0.92 + 0.08 * hash(tile)), far);
	} else if (pattern == 4) {
		col = flesh(cell);
	} else if (pattern == 5) {
		col = mix(mod(cell.x + cell.y, 2.0) < 1.0 ? base_color : alt_color, mix(base_color, alt_color, 0.5), smoothstep(0.6, 1.6, px));
		col *= 0.92 + 0.08 * h;
		// worn: rubbed pale and faded in patches, a few old stains
		float wear = smoothstep(0.58, 0.82, vnoise(cell * 0.06 + 9.0));
		float lum0 = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(lum0) * 1.12, wear * 0.45);
		col *= 1.0 - 0.22 * smoothstep(0.7, 0.8, age);
	}
	// wallpaper keeps its printed stripes, over a photographed paper surface
	if (pattern == 2 && detail_m > 0.0) col *= texture(detail, uv * texel_size / detail_m).r * 2.0;
	// grime: walls and furniture darken toward the floor and into the
	// ceiling corner, like dirt and soot that a box world doesn't have
	if (abs(onrm.y) < 0.5 && pattern != 4) {
		float fl = wpos.y >= 5.59 ? 5.6 : (wpos.y >= 2.79 ? 2.8 : (wpos.y >= -0.01 ? 0.0 : -2.6));
		float up = wpos.y - fl;
		col *= 1.0 - 0.28 * (1.0 - smoothstep(0.0, 0.32, up));
		col *= 1.0 - 0.2 * smoothstep(2.25, 2.58, up) * step(up, 2.62);
	}

	if (is_mimic > 0.5) {
		// the hide is greyer than the real thing: a subtle tell
		col = mix(col, hide_grey, 0.05 * (1.0 - skin_match));
		// skin_match: it takes the prop's colour exactly, and goes matte and a
		// little dark where the prop would be dull
		col *= mix(1.0, 0.82, skin_match);
		float d = dot(wpos - mimic_origin, normalize(mimic_face));
		// seams: thin dark lines where the hide is stretched over its body.
		// Faded out beyond ~2 m, so you have to walk up and inspect.
		float near = 1.0 - smoothstep(mix(1.3, 0.7, skin_match), mix(2.3, 1.4, skin_match), distance(wpos, CAMERA_POSITION_WORLD));
		float seam = abs(vnoise(cell * 0.09 + 11.0) - 0.5);
		col = mix(col, flesh_dark, step(seam, 0.02) * 0.8 * near);
		col = mix(col, flesh_dark, step(abs(d - flesh_cut), 0.03) * near);
		float f = max(step(d, flesh_cut), flesh_all);
		f = max(f, step(vnoise(cell * 0.11 + 5.0) * 0.9 + 0.05, flesh_mix));
		col = mix(col, flesh(cell), f);
	}
	col *= crease;
	ALBEDO = col;
	ROUGHNESS = 1.0;
	// moonlight your eyes have adjusted to: colourless, a little stronger on
	// upward faces, dithered like everything else
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	float moon = lum * dark_adapt * (0.22 + 0.1 * clamp(onrm.y, 0.0, 1.0));
	// adjusted eyes only make out dim shapes a few metres away; beyond that
	// it's black, so going without the torch feels blind
	float eye_d = distance(wpos, CAMERA_POSITION_WORLD);
	moon *= 1.0 - smoothstep(1.5, 5.0, eye_d);
	if (fog_end > 0.0) moon *= 1.0 - smoothstep(fog_end * 0.55, fog_end, eye_d);
	// dithered grey night vision (Ethan likes it). Cells are at least a
	// screen pixel (dlod), so they sit still on the surface instead of
	// glistening.
	// The faintest step never goes sparser than one cell in four: lone
	// dots on black read as specks, a quarter-tone reads as grey.
	// steps are spaced on a square-root curve, so the ones near black are
	// tiny: the dither texture shows in the greys, but the last dots before
	// black are too faint to read as specks
	float mq = dstep(sqrt(max(moon, 0.0)) * 14.0, bayer4(floor(uv / dlod)), smooth_night) / 14.0;
	moon = mq * mq;
	EMISSION = vec3(0.72, 0.78, 0.92) * moon;
	if (eyeshine > 0.0 && flash_pos.y > -500.0) {
		// retroreflection: needs the torch's light to reach the eye (inside
		// the beam or its spill just outside it) and the eye to face you.
		// Brightest in the spill, where the rest of it is still in the dark:
		// two or three pale points sitting in a corner.
		vec3 d = wpos - flash_pos;
		float dist = length(d);
		float r = acos(clamp(dot(d / max(dist, 1e-3), flash_dir), -1.0, 1.0)) / radians(torch_cone);
		float reach = smoothstep(2.1, 1.05, r);
		float lit_on = 1.0 - 0.55 * smoothstep(0.95, 0.6, r);
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wpos);
		float facing = smoothstep(0.35, 0.85, dot(normalize(eye_fwd), to_cam));
		float range = 1.0 - smoothstep(7.0, 14.0, dist);
		// it catches for a moment as the angle changes, never a steady lamp
		float glint = reach * lit_on * facing * range * eyeshine;
		glint *= 0.75 + 0.25 * sin(TIME * 7.0 + wpos.x * 40.0);
		EMISSION += vec3(0.85, 0.9, 0.62) * glint * 1.6;
	}
}

// The torch's beam pattern, like a cheap reflector torch: a hot centre, a
// dimmer band, a bright rim ring, uneven streaks from the dented reflector.
// r: 0 on the beam axis .. 1 at the edge of the cone.
float torch_cookie(vec3 p) {
	vec3 d = p - flash_pos;
	float dist = length(d);
	vec3 dn = d / max(dist, 1e-4);
	float ca = clamp(dot(dn, flash_dir), -1.0, 1.0);
	float r = acos(ca) / radians(torch_cone);
	vec3 side = normalize(cross(flash_dir, flash_up));
	vec3 up = cross(side, flash_dir);
	float th = atan(dot(dn, up), dot(dn, side));
	float k = 0.72;
	k += 0.75 * exp(-r * r / 0.03);                         // hot spot
	k -= 0.3 * exp(-pow((r - 0.52) / 0.12, 2.0));            // dim band
	k += 0.45 * exp(-pow((r - 0.84) / 0.06, 2.0));           // rim ring
	// reflector dents: streaks round the cone, stronger towards the rim
	float streak = sin(th * 5.0 + 1.3) * 0.5 + sin(th * 11.0 + r * 6.0) * 0.35 + sin(th * 3.0 - 0.7) * 0.4;
	k *= 1.0 + streak * 0.07 * smoothstep(0.1, 0.8, r);
	return max(k, 0.0);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 c = LIGHT_COLOR * ATTENUATION * ndl / PI;
	// is this the torch? Its light arrives from exactly where the torch is
	vec3 to_torch = normalize((VIEW_MATRIX * vec4(flash_pos - wpos, 0.0)).xyz);
	if (!LIGHT_IS_DIRECTIONAL && dot(to_torch, LIGHT) > 0.9995) {
		c *= torch_cookie(wpos);
		// Up close the torch must not blow surfaces out (open drawers, notes,
		// walls at arm's length): ease it down inside ~2 m and soft-limit what
		// is left so the hot spot and rim ring stay below white.
		float td = length(flash_pos - wpos);
		c *= mix(0.4, 1.0, smoothstep(0.2, 2.2, td));
		// tight torch: the light runs out a few metres off, quickly
		if (torch_fall > 0.0) c *= 1.0 - smoothstep(torch_fall * 0.35, torch_fall, td);
		float tm = max(c.r, max(c.g, c.b));
		if (tm > 0.0001) {
			c *= (1.4 * tm / (tm + 1.0)) / tm;   // soft limit: ~1.4 at most
		}
	}
	float i = max(c.r, max(c.g, c.b));
	vec2 uv = face_uv(tpos, tnrm) / texel_size;
	float b = bayer4(floor(uv / dlod));
	float lv = clamp(i, 0.0, 1.5) * light_levels;
	float q = dstep(lv, b, smooth_light) / light_levels;
	if (smooth_light > 0.5 && edge_dither > 0.5) {
		// smooth where it's lit, ordered dither where the light gives out and
		// all over the creature's dim parts, so its outline breaks up there
		float w = 1.0 - smoothstep(0.22, 0.5, i);
		w = max(w, is_mimic * (1.0 - smoothstep(0.3, 0.95, i)));
		q = mix(lv, dstep(lv, b, 0.0), w) / light_levels;
	}
	if (fog_end > 0.0) q *= 1.0 - smoothstep(fog_end * 0.55, fog_end, fdist);
	// the last step to black dithers too (sparser and sparser dots), in
	// cells about one screen pixel big, pinned to the surface
	if (i > 0.0001) {
		DIFFUSE_LIGHT += c / i * q;
	}
}
