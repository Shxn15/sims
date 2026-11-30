// Boden: Wiese mit Farbvariation + gefliester Test-Platz mit Meter-Raster in der Mitte,
// Sandstrand im Süden (trocken/nass), Meeresboden unter Wasser.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 grass_a : source_color = vec3(0.33, 0.62, 0.24);
uniform vec3 grass_b : source_color = vec3(0.47, 0.73, 0.30);
uniform vec3 grass_dry : source_color = vec3(0.72, 0.74, 0.40);
uniform vec3 rock_color : source_color = vec3(0.55, 0.53, 0.50);
uniform vec3 tile_a : source_color = vec3(0.75, 0.73, 0.70);
uniform vec3 tile_b : source_color = vec3(0.70, 0.68, 0.65);
uniform vec3 grout_color : source_color = vec3(0.55, 0.53, 0.50);
uniform vec3 grid_color : source_color = vec3(0.36, 0.56, 0.80);
uniform vec3 curb_color : source_color = vec3(0.74, 0.72, 0.70);
uniform float plaza_half = 30.0;
uniform float plaza_corner = 5.0;
uniform float curb_width = 0.6;
uniform vec3 sand_dry : source_color = vec3(0.96, 0.86, 0.64);
uniform vec3 sand_wet : source_color = vec3(0.74, 0.62, 0.44);
uniform vec3 seabed_color : source_color = vec3(0.82, 0.76, 0.58);
uniform float beach_z = 406.0;
uniform float beach_x0 = -142.0;
uniform float beach_x1 = 288.0;
uniform float sea_level = 0.0;

varying vec3 world_pos;
varying vec3 world_nrm;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(13.7, 7.3);
		a *= 0.5;
	}
	return v;
}

// Anti-aliasierte Rasterlinie: coord in Zellen-Einheiten, width = halbe Linienbreite in Zellen.
float grid_line(vec2 coord, float width) {
	vec2 fw = max(fwidth(coord), vec2(1e-5));
	vec2 d = abs(fract(coord - 0.5) - 0.5);
	vec2 l = 1.0 - smoothstep(vec2(width) - fw, vec2(width) + fw, d);
	// Bei großer Entfernung ausblenden (gegen Moiré)
	l *= clamp(1.0 - (fw - width) * 1.5, 0.0, 1.0);
	return max(l.x, l.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;

	// Platz-Maske: abgerundetes Quadrat (SDF)
	vec2 q = abs(p) - vec2(plaza_half - plaza_corner);
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - plaza_corner;
	float aa = max(fwidth(d), 0.01);
	float plaza = 1.0 - smoothstep(-aa, aa, d);
	float curb = smoothstep(-curb_width - aa, -curb_width + aa, d) * plaza;

	// Wiese
	float n_large = fbm(p * 0.035);
	float n_mid = fbm(p * 0.3 + 4.0);
	float n_fine = vnoise(p * 3.1);
	vec3 grass = mix(grass_a, grass_b, smoothstep(0.32, 0.68, n_large));
	grass = mix(grass, grass_dry, smoothstep(0.58, 0.82, n_mid) * 0.35);
	grass *= 0.9 + 0.18 * n_fine;
	float stripes = smoothstep(0.45, 0.55, abs(fract(p.x / 8.0) - 0.5) * 2.0);
	grass *= 0.965 + 0.05 * stripes * (1.0 - smoothstep(60.0, 110.0, length(p)));
	// Gras wird zum Platzrand hin etwas dunkler (Kontaktschatten-Gefühl)
	grass *= mix(0.88, 1.0, smoothstep(0.0, 1.6, d));
	// Steile Hänge -> Fels
	float slope = 1.0 - clamp(world_nrm.y, 0.0, 1.0);
	float rock = smoothstep(0.28, 0.42, slope + (n_mid - 0.5) * 0.15);
	grass = mix(grass, rock_color * (0.85 + 0.25 * n_fine), rock);

	// Fliesen (1 m) mit Fugen + 5-m-Rasterlinien
	vec2 tid = floor(p);
	vec3 tiles = mix(tile_a, tile_b, hash12(tid) * 0.9);
	tiles *= 0.965 + 0.06 * vnoise(p * 7.0);
	float grout = grid_line(p, 0.012);
	tiles = mix(tiles, grout_color, grout * 0.85);
	float major = grid_line(p / 5.0, 0.006);
	tiles = mix(tiles, grid_color, major * 0.6);
	// Achsen durch den Ursprung (Orientierung beim Testen)
	float axis_x = 1.0 - smoothstep(0.03, 0.03 + fwidth(p.y) * 1.5, abs(p.y));
	float axis_z = 1.0 - smoothstep(0.03, 0.03 + fwidth(p.x) * 1.5, abs(p.x));
	tiles = mix(tiles, vec3(0.86, 0.36, 0.32), axis_x * 0.55);
	tiles = mix(tiles, vec3(0.36, 0.62, 0.86), axis_z * 0.55);
	tiles = mix(tiles, curb_color * (0.95 + 0.05 * n_fine), curb);

	vec3 col = mix(grass, tiles, plaza);
	// Sandstrand südlich der Promenade, Sand/Meeresboden überall am und unter dem Wasser
	float edge_noise = (n_mid - 0.5) * 2.5;
	float beach = smoothstep(beach_z - 0.8, beach_z + 0.8, p.y + edge_noise * 0.3)
			* smoothstep(beach_x0 - 3.0, beach_x0 + 1.0, p.x) * (1.0 - smoothstep(beach_x1 + 2.0, beach_x1 + 8.0, p.x));
	float near_sea = (1.0 - smoothstep(0.7, 1.8 + edge_noise * 0.4, world_pos.y - sea_level)) * smoothstep(440.0, 452.0, p.y);
	float sand = clamp(max(beach, near_sea), 0.0, 1.0);
	if (sand > 0.001) {
		float ripple = sin(p.y * 2.3 + vnoise(p * 0.6) * 4.0) * 0.5 + 0.5;
		vec3 dry = sand_dry * (0.93 + 0.08 * n_fine + 0.04 * ripple) * (0.96 + 0.06 * fbm(p * 0.08));
		float wet = 1.0 - smoothstep(-0.05, 0.55, world_pos.y - sea_level);
		float under = 1.0 - smoothstep(-0.6, -0.1, world_pos.y - sea_level);
		vec3 sc = mix(dry, sand_wet * (0.92 + 0.1 * ripple), wet);
		sc = mix(sc, seabed_color * (0.85 + 0.2 * ripple), under);
		col = mix(col, sc, sand);
	}
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.96, 0.78, plaza), 0.9, sand);
	SPECULAR = mix(mix(0.25, 0.4, plaza), 0.2, sand);
}
