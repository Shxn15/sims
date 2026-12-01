// Werkstatt-Material: Ziegel (mit Relief), Beton-Estrich, lackiertes Metall, Rolltor-Lamellen, Leuchten,
// Gummi, Holz, Warnstreifen, Fenster, Chrom, Lochwand, Schilder, Gitterroste.
// Material-ID in UV2.x, Zufallswert in UV2.y, Grundfarbe in COLOR, Musterkoordinaten (Meter) in UV.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float lights_on = 1.0;

varying flat int mat_id;
varying float rnd;
varying vec3 lpos;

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
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += vnoise(p) * a;
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

void vertex() {
	mat_id = int(UV2.x + 0.5);
	rnd = UV2.y;
	lpos = VERTEX;
}

// Relief aus einer Höhenfunktion über Bildschirm-Ableitungen (Bump-Mapping ohne Tangenten)
vec3 bump(vec3 n, vec3 vtx, float h, float strength) {
	vec3 dpdx = dFdx(vtx);
	vec3 dpdy = dFdy(vtx);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
	return normalize(abs(det) * n - grad * strength);
}

void fragment() {
	vec3 col = COLOR.rgb;
	float rough = 0.8;
	float spec = 0.3;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	vec2 uv = UV;
	vec3 n = NORMAL;
	switch (mat_id) {
		case 1: { // Ziegel (Läuferverband), Fugen vertieft, Farbe je Stein, Schmutz unten
			float bh = 0.075;
			float bl = 0.24;
			float row = floor(uv.y / bh);
			float bx = uv.x / bl + mod(row, 2.0) * 0.5;
			vec2 id = vec2(floor(bx), row);
			vec2 f = vec2(fract(bx) * bl, fract(uv.y / bh) * bh);
			float mortar_w = 0.009;
			float dx = min(f.x, bl - f.x);
			float dy = min(f.y, bh - f.y);
			float m = 1.0 - smoothstep(mortar_w * 0.6, mortar_w, min(dx, dy));
			float hb = hash12(id + rnd * 13.0);
			vec3 brick = col * (0.82 + 0.3 * hb) * (0.9 + 0.2 * vnoise(uv * 40.0));
			brick *= 1.0 - 0.18 * fbm(uv * 3.0 + rnd * 5.0);
			col = mix(brick, vec3(0.78, 0.77, 0.74) * (0.85 + 0.15 * COLOR.r), m);
			// Schmutz zum Boden hin
			float grime = smoothstep(0.9, 0.0, lpos.y) * 0.35 * fbm(uv * 2.0);
			col *= 1.0 - grime;
			float h = (1.0 - m) * 0.004 + vnoise(uv * 60.0) * 0.0008;
			n = bump(n, VERTEX, h, 1.0);
			rough = 0.9;
			spec = 0.2;
			break;
		}
		case 2: { // Betonestrich mit Sprenkeln, Fugen und Ölflecken
			float speck = step(0.93, hash12(floor(uv * 160.0)));
			float speck2 = step(0.96, hash12(floor(uv * 90.0) + 3.0));
			col *= 0.88 + 0.16 * fbm(uv * 1.6);
			col = mix(col, vec3(0.92), speck * 0.35);
			col = mix(col, vec3(0.2), speck2 * 0.3);
			float stain = smoothstep(0.62, 0.78, fbm(uv * 0.55 + 7.0));
			col = mix(col, col * 0.45, stain * 0.7);
			float jx = 1.0 - smoothstep(0.0, 0.012, abs(fract(uv.x / 3.0) - 0.5) * 3.0 - 1.485);
			float joint = max(1.0 - smoothstep(0.004, 0.01, abs(fract(uv.x / 3.0 + 0.5) - 0.5) * 3.0),
					1.0 - smoothstep(0.004, 0.01, abs(fract(uv.y / 3.0 + 0.5) - 0.5) * 3.0));
			col *= 1.0 - joint * 0.4;
			rough = mix(0.55, 0.25, stain);
			spec = 0.45;
			n = bump(n, VERTEX, -joint * 0.002, 1.0);
			break;
		}
		case 3: { // lackiertes Metall (Schränke, Regale), leicht abgenutzt
			float wear = smoothstep(0.7, 0.85, fbm(uv * 8.0 + rnd * 9.0));
			col = mix(col, vec3(0.55), wear * 0.5);
			rough = 0.38;
			spec = 0.5;
			metal = 0.3;
			break;
		}
		case 4: { // Rolltor: Lamellen
			float l = fract(uv.y / 0.11);
			float rib = smoothstep(0.0, 0.25, l) * smoothstep(1.0, 0.75, l);
			col *= 0.75 + 0.3 * rib;
			n = bump(n, VERTEX, rib * 0.008, 1.0);
			rough = 0.45;
			metal = 0.6;
			spec = 0.5;
			break;
		}
		case 5: { // Leuchtröhre / Wandleuchte
			col = vec3(0.95, 0.97, 1.0);
			emit = vec3(1.0, 0.98, 0.92) * (0.6 + 3.4 * lights_on) * COLOR.r;
			rough = 0.2;
			break;
		}
		case 6: { // Gummi (Reifen) mit Profil
			float tread = step(0.5, fract(uv.x * 12.0)) * 0.3;
			col = vec3(0.07) * (1.0 - tread * COLOR.g);
			rough = 0.9;
			spec = 0.15;
			break;
		}
		case 7: { // Holz (Werkbank-Platte)
			float grain = fbm(vec2(uv.x * 2.0, uv.y * 28.0) + rnd * 4.0);
			col *= 0.75 + 0.45 * grain;
			rough = 0.7;
			break;
		}
		case 8: { // Warnstreifen gelb/schwarz
			float s = step(0.5, fract((uv.x + uv.y) / 0.3));
			col = mix(vec3(0.95, 0.75, 0.08), vec3(0.06), s);
			col *= 0.85 + 0.15 * vnoise(uv * 30.0);
			rough = 0.6;
			break;
		}
		case 9: { // Fenster (Tageslicht von außen)
			col = vec3(0.6, 0.75, 0.9);
			emit = vec3(0.55, 0.7, 0.9) * 0.9;
			rough = 0.05;
			spec = 0.9;
			float bar = 1.0 - smoothstep(0.015, 0.025, min(abs(fract(uv.x / 0.6) - 0.5) * 0.6, abs(fract(uv.y / 0.5) - 0.5) * 0.5));
			col = mix(col, vec3(0.15), bar);
			emit *= 1.0 - bar;
			break;
		}
		case 10: { // Chrom / Werkzeugstahl
			rough = 0.15;
			metal = 1.0;
			spec = 0.9;
			break;
		}
		case 11: { // Lochwand
			vec2 q = fract(uv / 0.05) - 0.5;
			float hole = 1.0 - smoothstep(0.12, 0.18, length(q));
			col = mix(col, vec3(0.03), hole);
			rough = 0.75;
			break;
		}
		case 12: { // leuchtendes Schild
			emit = col * (0.4 + 1.6 * lights_on);
			rough = 0.3;
			break;
		}
		case 13: { // Gitterrost
			vec2 q = abs(fract(uv / vec2(0.04, 0.12)) - 0.5);
			float bar = step(0.38, max(q.x, q.y * 0.4));
			col = mix(vec3(0.02), col, bar);
			metal = 0.7;
			rough = 0.5;
			break;
		}
		case 14: { // Putz / gestrichene Wand (Decke)
			col *= 0.93 + 0.08 * fbm(uv * 2.5);
			rough = 0.95;
			break;
		}
		case 15: { // Kunststoff
			rough = 0.5;
			spec = 0.4;
			break;
		}
		default: {
			col *= 0.95 + 0.08 * vnoise(uv * 5.0);
			break;
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	EMISSION = emit;
	NORMAL = n;
}
