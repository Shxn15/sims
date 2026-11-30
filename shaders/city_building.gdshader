// Ein gemeinsamer Shader für fast alle Stadt-Geometrie (Gebäude, Möbel, Gehwege, Deko).
// Material-ID in UV2.x (siehe scripts/city/mesh_builder.gd), Zufallswert in UV2.y,
// Grundfarbe in COLOR, Musterkoordinaten (Meter) in UV.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

global uniform float city_night;

varying flat int mat_id;
varying float rnd;
varying float wy;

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

// Anti-aliasierte Fuge: 1 auf der Linie (Abstand zu ganzzahligen Werten < w)
float joint(float x, float w) {
	float fw = max(fwidth(x), 1e-4);
	float d = abs(fract(x - 0.5) - 0.5);
	return (1.0 - smoothstep(w - fw, w + fw, d)) * clamp(1.5 - fw * 4.0, 0.0, 1.0);
}

void vertex() {
	mat_id = int(UV2.x + 0.5);
	rnd = UV2.y;
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float rough = 0.85;
	float spec = 0.3;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	vec2 uv = UV;
	switch (mat_id) {
		case 1: { // Putz
			col *= 0.94 + 0.08 * vnoise(uv * 2.3) + 0.04 * vnoise(uv * 13.0);
			rough = 0.92;
			break;
		}
		case 2: { // Ziegel
			float row = floor(uv.y / 0.22);
			float off = mod(row, 2.0) * 0.5;
			float bx = uv.x / 0.46 + off;
			float id = floor(bx);
			float m = max(joint(uv.y / 0.22, 0.06), joint(bx, 0.035));
			col *= 0.88 + 0.2 * hash12(vec2(id, row));
			col = mix(col, vec3(0.86, 0.84, 0.8), m * 0.85);
			rough = 0.9;
			break;
		}
		case 3: { // Holz-Verschalung
			float b = uv.y / 0.21;
			float g = joint(b, 0.05);
			col *= 0.9 + 0.12 * fract(b) + 0.05 * vnoise(vec2(uv.x * 0.6, floor(b) * 3.1));
			col *= 1.0 - g * 0.35;
			rough = 0.8;
			break;
		}
		case 4: { // Dachziegel (UV.x entlang First, UV.y die Schräge hinab)
			float r = uv.y / 0.32;
			float row = floor(r);
			float c = uv.x / 0.24 + mod(row, 2.0) * 0.5;
			float tile = hash12(vec2(floor(c), row));
			col *= 0.82 + 0.16 * tile;
			col *= 0.78 + 0.3 * smoothstep(0.0, 0.85, fract(r));
			col *= 1.0 - joint(c, 0.03) * 0.25;
			rough = 0.7;
			spec = 0.4;
			break;
		}
		case 5: { // Holzdielen
			float pr = uv.y / 0.17;
			float row = floor(pr);
			float pl = uv.x / 1.3 + hash12(vec2(row, 1.7));
			float id = floor(pl);
			float grain = vnoise(vec2(uv.x * 3.0, uv.y * 40.0));
			col *= 0.84 + 0.14 * hash12(vec2(id, row)) + 0.08 * grain;
			col *= 1.0 - 0.35 * max(joint(pr, 0.04), joint(pl, 0.006));
			rough = 0.55;
			spec = 0.45;
			break;
		}
		case 6: { // Fliesen
			vec2 t = uv / 0.3;
			float g = max(joint(t.x, 0.04), joint(t.y, 0.04));
			col *= 0.95 + 0.06 * hash12(floor(t));
			col = mix(col, col * 0.75, g);
			rough = 0.25;
			spec = 0.55;
			break;
		}
		case 7: { // Beton
			col *= 0.9 + 0.1 * vnoise(uv * 1.7) + 0.05 * vnoise(uv * 9.0);
			col *= 1.0 - 0.12 * max(joint(uv.x / 3.0, 0.004), joint(uv.y / 3.0, 0.004));
			rough = 0.95;
			break;
		}
		case 8: { // Stoff
			col *= 0.92 + 0.1 * vnoise(uv * 24.0);
			rough = 1.0;
			spec = 0.1;
			break;
		}
		case 9: { // Metall
			metal = 0.65;
			rough = 0.35;
			spec = 0.5;
			break;
		}
		case 10: { // Fassadenfenster (undurchsichtig), nachts zufällig beleuchtet
			float sky = smoothstep(-0.2, 1.4, fract(uv.y / 3.3) * 1.2);
			col = mix(vec3(0.16, 0.22, 0.32), vec3(0.55, 0.68, 0.82), sky * 0.6) * (0.85 + 0.3 * rnd);
			rough = 0.12;
			spec = 0.7;
			float lit = step(0.42, fract(rnd * 7.13 + 0.31));
			vec3 warm = mix(vec3(1.0, 0.78, 0.45), vec3(0.95, 0.9, 0.75), fract(rnd * 3.7));
			emit = warm * lit * city_night * 1.6;
			col = mix(col, warm * 0.6, lit * city_night * 0.7);
			break;
		}
		case 11: { // Lampe / Leuchtfläche
			emit = col * (0.15 + city_night * 3.5);
			rough = 0.3;
			break;
		}
		case 12: { // Gehwegplatten (UV.x = Abstand vom Bordstein)
			float curb = 1.0 - smoothstep(0.26, 0.3, uv.x);
			vec2 t = vec2((uv.x - 0.3) / 0.5, uv.y / 0.5);
			float g = max(joint(t.x, 0.03), joint(t.y, 0.03));
			col *= 0.93 + 0.08 * hash12(floor(t) + 3.0) + 0.04 * vnoise(uv * 6.0);
			col = mix(col, col * 0.8, g * (1.0 - curb));
			col = mix(col, vec3(0.84, 0.83, 0.8) * (0.95 + 0.05 * vnoise(uv * 5.0)), curb);
			rough = 0.9;
			break;
		}
		case 13: { // Parkplatz-Asphalt
			col *= 0.9 + 0.1 * vnoise(uv * 0.5) + 0.06 * vnoise(uv * 7.0);
			rough = 0.9;
			break;
		}
		case 14: { // Gras / Hecke
			col *= 0.8 + 0.3 * vnoise(uv * 3.5) + 0.12 * vnoise(uv * 17.0);
			rough = 0.95;
			spec = 0.15;
			break;
		}
		case 15: { // Wasser
			float w = vnoise(uv * 1.5 + vec2(TIME * 0.3, TIME * 0.17)) + vnoise(uv * 3.1 - vec2(TIME * 0.2, 0.0));
			col *= 0.85 + 0.2 * w;
			rough = 0.05;
			spec = 0.9;
			break;
		}
		case 16: { // Bildschirm
			col *= 0.8 + 0.2 * sin(TIME * 2.0 + uv.x * 3.0);
			emit = col * 0.9;
			rough = 0.15;
			spec = 0.6;
			break;
		}
		case 17: { // glänzend (Keramik, Lack)
			rough = 0.22;
			spec = 0.6;
			break;
		}
		case 18: { // Wellen-/Zebrapflaster (Strandpromenade, Palmenpromenade)
			float band = uv.x / 1.35 + sin(uv.y * 0.42 + uv.x * 0.05) * 0.55;
			float fw = max(fwidth(band), 1e-4);
			float d = abs(fract(band) - 0.5);
			float dark = smoothstep(0.25 - fw, 0.25 + fw, d);
			col = mix(col, col * vec3(0.17, 0.165, 0.18), dark * clamp(1.6 - fw * 2.0, 0.0, 1.0));
			col *= 0.95 + 0.07 * vnoise(uv * 4.0);
			rough = 0.8;
			break;
		}
		default: {
			break;
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	EMISSION = emit;
}
