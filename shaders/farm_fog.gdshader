// Volumetric-looking fog for the open farm: lots of soft camera-facing puffs
// at every height, drifting on their own and wrapped round the camera so there
// is always fog about you and none where you've left. Anything walking
// through (you, the creature, and the trail they leave) shoves the puffs
// aside and swirls them, so a gap opening in the fog is a tell.
// The puffs live in a box that follows the camera; the box edge fades.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix, fog_disabled;

const int N_PUSH = 12;

uniform float night = 0.0;
uniform float strength = 1.0;
uniform float box = 48.0;
uniform vec2 wind = vec2(0.22, 0.08);
uniform vec3 torch_pos = vec3(0.0);
uniform vec3 torch_dir = vec3(0.0, 0.0, -1.0);
uniform float torch_on = 0.0;
// xyz where something is moving through the fog, w how hard (0 = nobody)
uniform vec4 pushes[N_PUSH];
// the nearest lit lamps (porch, barn, house lamps through the windows): xyz, w range; zero range = none
uniform vec4 lamps[6];
uniform float lamp_glow[6];

varying vec3 wp;
varying vec3 ctr;     // centre of this puff, after drifting and shoving
varying float v_rand;
varying float v_size;
varying float v_edge;
varying vec2 v_uv;

const vec4 HOLES[4] = vec4[4](
	vec4(-6.4, -17.6, 6.4, 0.4),     // house and rear wing
	vec4(5.9, -9.4, 18.4, -0.6),     // passage and garage
	vec4(-17.4, -12.4, -5.8, -3.6),  // greenhouse
	vec4(-6.4, -56.4, 6.4, -45.6));  // barn

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// how strongly pusher i grips a point, 0..1
float grip(vec3 p, vec4 q, float radius) {
	vec2 d = p.xz - q.xz;
	float r = length(vec3(d.x, max(p.y - q.y - 1.6, 0.0) * 0.7, d.y));   // a body, not a pillar
	return (1.0 - smoothstep(0.0, radius, r)) * clamp(q.w, 0.0, 1.0);
}

void vertex() {
	float seed = INSTANCE_CUSTOM.x;       // 0..1 random per puff
	float size = INSTANCE_CUSTOM.y;       // metres across
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	// the wind carries the whole field along; wrap it round the camera
	vec2 xz = base.xz + wind * TIME;
	xz = cam.xz + mod(xz - cam.xz + box * 0.5, box) - box * 0.5;
	vec3 c = vec3(xz.x, base.y, xz.y);
	// each puff also wanders on its own, slowly
	float t = TIME * (0.12 + seed * 0.1) + seed * 40.0;
	c += vec3(sin(t * 1.3), sin(t * 0.9 + 2.0) * 0.25, cos(t * 1.1)) * (0.6 + size * 0.15);
	// shoved aside and swirled by whatever moves through it
	for (int i = 0; i < N_PUSH; i++) {
		vec4 q = pushes[i];
		if (q.w <= 0.0) continue;
		float g = grip(c, q, 3.2);
		vec3 away = c - q.xyz;
		away.y *= 0.4;
		vec3 dir = normalize(away + vec3(0.0001));
		vec3 swirl = vec3(-dir.z, 0.0, dir.x);
		c += (dir * 1.7 + swirl * 1.1 + vec3(0.0, 0.35, 0.0)) * g;
	}
	ctr = c;
	v_rand = seed;
	v_size = size;
	vec2 corner = VERTEX.xy;     // quad of unit size
	v_uv = corner * 2.0;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	// spin a little so overlapping puffs don't line up
	float a = seed * 6.2831 + TIME * (seed - 0.5) * 0.06;
	vec2 rc = vec2(cos(a) * corner.x - sin(a) * corner.y, sin(a) * corner.x + cos(a) * corner.y);
	wp = c + (right * rc.x + up * rc.y) * size;
	v_edge = 1.0 - smoothstep(box * 0.33, box * 0.5, max(abs(c.x - cam.x), abs(c.z - cam.z)));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

void fragment() {
	// never indoors, and fading out round the walls
	float hole = 1.0;
	for (int k = 0; k < 4; k++) {
		vec4 r = HOLES[k];
		vec2 dd = max(vec2(r.x - wp.x, r.y - wp.z), vec2(wp.x - r.z, wp.z - r.w));
		float outside = max(dd.x, dd.y);
		hole = min(hole, smoothstep(0.0, 1.6, outside));
	}
	float r2 = dot(v_uv, v_uv) * 0.25;   // 0 centre .. 1 edge
	float soft = pow(clamp(1.0 - sqrt(r2), 0.0, 1.0), 1.7);
	// lumpy edge, a different lump per puff
	float lump = 0.75 + 0.25 * sin(atan(v_uv.y, v_uv.x) * 3.0 + v_rand * 30.0 + TIME * 0.1);
	float a = soft * lump;
	float cd = distance(wp, INV_VIEW_MATRIX[3].xyz);
	a *= smoothstep(0.6, 3.0, cd);                         // not in your face
	a *= smoothstep(0.0, 0.5, wp.y);                       // ground hides its foot
	a *= v_edge * hole;
	// a gap where something moves through: carve the fog itself too
	float carve = 0.0;
	for (int i = 0; i < N_PUSH; i++) {
		vec4 q = pushes[i];
		if (q.w <= 0.0) continue;
		carve = max(carve, grip(wp, q, 1.9));
	}
	a *= 1.0 - 0.8 * carve;
	// the torch lights it, strongest in the beam
	vec3 to = wp - torch_pos;
	float td = length(to);
	float cone = smoothstep(0.84, 0.97, dot(to / max(td, 0.001), torch_dir)) * torch_on;
	float lit = cone * (1.0 - smoothstep(3.0, 16.0, td));
	vec3 base = mix(vec3(0.5, 0.45, 0.42), vec3(0.09, 0.105, 0.14), night);
	// puffs low down are a touch denser and darker than the wisps overhead
	float low = 1.0 - smoothstep(0.2, 2.4, wp.y);
	// lamps light the fog round them: the porch light haloes, windows glow into the yard
	float lamp = 0.0;
	for (int i = 0; i < 6; i++) {
		float rg = lamps[i].w;
		if (rg <= 0.0) continue;
		float k = 1.0 - clamp(distance(wp, lamps[i].xyz) / rg, 0.0, 1.0);
		lamp += k * k * lamp_glow[i];
	}
	lamp = min(lamp, 1.5);
	ALBEDO = base * (0.85 + 0.15 * low) + vec3(0.9, 0.85, 0.7) * lit * 0.6 + vec3(1.0, 0.72, 0.42) * lamp * 0.7;
	ALPHA = clamp(a * strength * (0.17 + 0.05 * low + lit * 0.28 + lamp * 0.3), 0.0, 0.6);
}
