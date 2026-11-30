// Meer im Cartoon-Stil: türkis im Flachen, tiefblau draußen, durchsichtig über dem Sand,
// Schaum an Strand, Stegen, Felsen und Booten, sanfte Wellen (gleiche Formel wie OceanWaves.gd).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, world_vertex_coords;

global uniform float ocean_time;
global uniform float city_night;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform vec3 shallow_color : source_color = vec3(0.16, 0.8, 0.8);
uniform vec3 deep_color : source_color = vec3(0.02, 0.27, 0.52);
uniform vec3 foam_color : source_color = vec3(0.97, 0.99, 1.0);
uniform float sea_level = 0.0;
uniform float shore_z = 470.0;
uniform float quay_z = 458.0;
uniform float harbor_x1 = -150.0;
uniform float clip_z = 452.0;           // nördlich davon kein Meer (Stadt)
uniform float wave_fade_begin = 190.0;  // Abstand zur Mesh-Mitte, ab dem Wellen auslaufen
uniform float wave_fade_end = 245.0;

varying vec3 world_pos;
varying float amp_v;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float amp_factor(vec2 p) {
	float shore = smoothstep(shore_z + 1.0, shore_z + 45.0, p.y);
	float in_harbor = (1.0 - smoothstep(harbor_x1 - 10.0, harbor_x1 + 15.0, p.x)) * (1.0 - smoothstep(quay_z + 70.0, quay_z + 110.0, p.y));
	float harbor = 1.0 - in_harbor * 0.8;
	return shore * harbor * 0.85 + 0.15 * harbor;
}

// Welle i: Richtung d, Wellenzahl k, Amplitude a, Geschwindigkeit c
void wave(vec2 p, vec2 d, float len, float a, float c, inout float h, inout vec2 grad) {
	vec2 dn = normalize(d);
	float k = 6.2831853 / len;
	float ph = k * dot(dn, p) - k * c * ocean_time;
	h += a * sin(ph);
	grad += a * k * cos(ph) * dn;
}

void waves(vec2 p, out float h, out vec2 grad) {
	h = 0.0;
	grad = vec2(0.0);
	wave(p, vec2(0.15, -1.0), 38.0, 0.30, 5.2, h, grad);
	wave(p, vec2(-0.5, -1.0), 21.0, 0.15, 3.9, h, grad);
	wave(p, vec2(0.7, -0.6), 13.0, 0.075, 3.0, h, grad);
	wave(p, vec2(-0.2, -0.9), 7.5, 0.04, 2.3, h, grad);
}

void vertex() {
	// world_vertex_coords: VERTEX ist bereits in Weltkoordinaten (Mesh wird nur verschoben)
	vec3 wp = VERTEX;
	vec2 center = MODEL_MATRIX[3].xz;
	float fade = 1.0 - smoothstep(wave_fade_begin, wave_fade_end, max(abs(wp.x - center.x), abs(wp.z - center.y)));
	float amp = amp_factor(wp.xz) * fade;
	float h;
	vec2 g;
	waves(wp.xz, h, g);
	wp.y = sea_level + h * amp;
	VERTEX = wp;
	world_pos = wp;
	amp_v = amp;
	NORMAL = normalize(vec3(-g.x * amp, 1.0, -g.y * amp));
}

void fragment() {
	if (world_pos.z < clip_z) {
		discard;
	}
	// Szene hinter dem Wasser (Tiefenpuffer) -> Wassertiefe entlang der Senkrechten und des Blicks
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec4 view_scene = INV_PROJECTION_MATRIX * ndc;
	view_scene.xyz /= view_scene.w;
	vec3 scene_world = (INV_VIEW_MATRIX * vec4(view_scene.xyz, 1.0)).xyz;
	float vert_depth = world_pos.y - scene_world.y;
	float view_depth = length(view_scene.xyz) - length(VERTEX);
	if (depth <= 0.000001) {
		vert_depth = 60.0;
		view_depth = 600.0;
	}
	float thick = clamp(min(vert_depth, view_depth * 0.6), 0.0, 80.0);

	// Farbe: türkis über Sand, tiefblau draußen
	float deepness = 1.0 - exp(-thick * 0.14);
	vec3 col = mix(shallow_color, deep_color, deepness);
	// leichte Farbflecken (Algen/Sandbänke)
	col *= 0.94 + 0.1 * vnoise(world_pos.xz * 0.05 + vec2(ocean_time * 0.01, 0.0));

	// Detail-Normalen (zwei Rauschschichten, die wandern)
	vec2 p = world_pos.xz;
	float e = 0.35;
	vec2 q1 = p * 0.35 + vec2(ocean_time * 0.12, ocean_time * 0.07);
	vec2 q2 = p * 0.9 - vec2(ocean_time * 0.18, -ocean_time * 0.05);
	float n0 = vnoise(q1) * 0.6 + vnoise(q2) * 0.4;
	float nx = vnoise(q1 + vec2(e, 0.0)) * 0.6 + vnoise(q2 + vec2(e, 0.0)) * 0.4;
	float nz = vnoise(q1 + vec2(0.0, e)) * 0.6 + vnoise(q2 + vec2(0.0, e)) * 0.4;
	float h;
	vec2 g;
	waves(p, h, g);
	vec3 wn = normalize(vec3(-g.x * amp_v - (nx - n0) * 0.55, 1.0, -g.y * amp_v - (nz - n0) * 0.55));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	// Schaum: an Ufer/Objekten (geringe Tiefe), Wellenkämme draußen, Brandungslinien am Strand
	float foam_noise = vnoise(p * 1.3 + vec2(ocean_time * 0.3, 0.0)) * 0.6 + vnoise(p * 3.7 - vec2(0.0, ocean_time * 0.4)) * 0.4;
	float edge = 1.0 - smoothstep(0.05, 0.55 + foam_noise * 0.5, min(thick, view_depth));
	float crest = smoothstep(0.86, 1.0, (h / 0.5) * amp_v + foam_noise * 0.18) * amp_v;
	float surf_zone = smoothstep(shore_z - 4.0, shore_z, p.y) * (1.0 - smoothstep(shore_z + 6.0, shore_z + 14.0, p.y))
			* smoothstep(harbor_x1 + 4.0, harbor_x1 + 14.0, p.x);
	float bands = smoothstep(0.88, 0.97, sin((p.y - shore_z) * 0.7 + ocean_time * 1.6 + foam_noise * 1.5) * 0.5 + 0.5) * surf_zone;
	float foam = clamp(max(edge, max(crest * 0.55, bands * 0.7)), 0.0, 1.0);
	foam *= step(0.4, foam_noise + foam * 0.5);
	col = mix(col, foam_color, foam);

	ALBEDO = col;
	ROUGHNESS = mix(0.04, 0.6, foam);
	SPECULAR = mix(0.65, 0.2, foam);
	METALLIC = 0.0;
	// Nachts etwas dunkler, aber nicht schwarz
	EMISSION = col * 0.03 * (1.0 - city_night);
	ALPHA = clamp(mix(0.25, 1.0, 1.0 - exp(-thick * 0.75)) + foam, 0.0, 1.0);
}
