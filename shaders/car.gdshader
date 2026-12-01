// Auto-Material (v0.4): Lack mit Lackarten (Glanz, Metallic, Perlmutt, Matt, Seidenmatt, Chrom, Candy),
// Chrom, Lichter (Scheinwerferfarbe), Reifen mit Profil, Innenraum (Farbe, Stoff/Leder/Alcantara/Carbon,
// gesteppte Sitze), Felgen (Farbe/Oberfläche), Bremsen, Carbon, Kühlergrill, Kennzeichen, Neon,
// Kratzer und Schmutz je Schadenszone.
//
// Vertex-Daten: COLOR = Grundfarbe, UV2.x = Material-ID, UV = Auto-Koordinaten (x, z), UV2.y = Auto-Höhe y
// (für Kratzer/Muster, bleibt beim Verbeulen am Blech „kleben“).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 paint : source_color = vec3(0.9, 0.35, 0.3);
uniform vec4 paint2_fx = vec4(0.9, 0.6, 0.9, 0.0);     // rgb = Effektfarbe, a = Lackart
uniform vec4 lights = vec4(0.0);                       // x = Abblendlicht, y = Bremse, z = Rückfahrlicht, w = Neon an
uniform vec3 head_color : source_color = vec3(1.0, 0.88, 0.66);
uniform vec4 interior = vec4(0.07, 0.07, 0.08, 0.0);   // rgb = Farbe, a = Material + 4 * Sitzstil
uniform vec4 rim = vec4(0.78, 0.79, 0.8, 0.0);         // rgb = Farbe, a = Oberfläche (0 Lack, 1 Chrom, 2 matt)
uniform vec4 caliper_neon = vec4(0.32, 0.33, 0.35, 0.0); // rgb = Bremssattel, a = Reifenart
uniform vec3 neon_color : source_color = vec3(0.2, 0.5, 1.0);
uniform vec4 damage = vec4(0.0);                       // Zonen: vorne, hinten, links, rechts
uniform vec2 dims = vec2(0.9, 2.1);                    // halbe Breite, halbe Länge

varying flat int mat_id;
varying vec3 cpos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Kratzer: lange, dünne Linien in mehreren Richtungen
float scratches(vec2 p) {
	float s = 0.0;
	for (int k = 0; k < 3; k++) {
		float a = float(k) * 1.9 + 0.4;
		mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec2 q = r * p;
		float line = vnoise(vec2(q.x * 1.2, q.y * 70.0));
		float mask = vnoise(q * 3.0 + float(k) * 7.0);
		s = max(s, smoothstep(0.86, 0.93, line) * smoothstep(0.45, 0.75, mask));
	}
	return s;
}

void vertex() {
	mat_id = int(UV2.x + 0.5);
	cpos = vec3(UV.x, UV2.y, UV.y);
}

void fragment() {
	vec3 col = COLOR.rgb;
	float rough = 0.6;
	float spec = 0.4;
	float metal = 0.0;
	float coat = 0.0;
	float coat_rough = 0.1;
	vec3 emit = vec3(0.0);
	bool dmg = false;
	switch (mat_id) {
		case 1: { // Lack
			int fx = int(paint2_fx.a + 0.5);
			col = paint * COLOR.r;
			float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
			if (fx == 0) {          // Glanz
				rough = 0.24; spec = 0.55; coat = 1.0; coat_rough = 0.05;
			} else if (fx == 1) {   // Metallic: feine funkelnde Partikel
				float fl = hash13(floor(cpos * 420.0));
				float fade = clamp(1.0 - length(fwidth(cpos)) * 260.0, 0.0, 1.0);
				col *= 0.82 + 0.3 * fl * fade;
				rough = 0.34 - 0.12 * fl * fade; metal = 0.55; spec = 0.6; coat = 1.0; coat_rough = 0.04;
			} else if (fx == 2) {   // Perlmutt: Farbwechsel zum Rand hin
				float fl = hash13(floor(cpos * 300.0));
				col = mix(col, paint2_fx.rgb, clamp(fres * 1.6 + 0.12, 0.0, 0.85));
				col *= 0.92 + 0.12 * fl;
				rough = 0.28; metal = 0.35; spec = 0.6; coat = 1.0; coat_rough = 0.04;
			} else if (fx == 3) {   // Matt
				rough = 0.78; spec = 0.25;
			} else if (fx == 4) {   // Seidenmatt
				rough = 0.5; spec = 0.4; coat = 0.35; coat_rough = 0.45;
			} else if (fx == 5) {   // Chrom
				col = mix(paint, vec3(1.0), 0.25) * 0.95;
				rough = 0.07; metal = 1.0; spec = 0.9;
			} else {                // Candy: tiefe, gesättigte Farbe
				col = paint * paint * 1.25 * COLOR.r;
				rough = 0.16; metal = 0.45; spec = 0.7; coat = 1.0; coat_rough = 0.02;
			}
			dmg = true;
			break;
		}
		case 2: { // Chrom
			rough = 0.12; metal = 1.0; spec = 0.9;
			dmg = true;
			break;
		}
		case 3: { // Scheinwerfer
			col = mix(vec3(0.85), head_color, 0.35);
			emit = head_color * (0.35 + lights.x * 4.0);
			rough = 0.05; spec = 0.9;
			break;
		}
		case 4: { // Rücklicht
			col = vec3(0.6, 0.04, 0.04);
			emit = vec3(1.0, 0.06, 0.04) * (0.18 + lights.x * 0.9 + lights.y * 4.0);
			rough = 0.1; spec = 0.8;
			break;
		}
		case 5: { // Reifen (UV.x = Umfang in m, UV.y = Breite) mit Profil
			int tire = int(caliper_neon.a + 0.5);
			float tread = 0.0;
			if (COLOR.g > 0.5 && tire < 3) {
				float u = cpos.x;
				float w = cpos.z;
				float block = step(0.5, fract(u * (tire == 2 ? 9.0 : 14.0) + step(0.0, w) * 0.5));
				float groove = 1.0 - smoothstep(0.004, 0.009, abs(abs(w) - 0.045));
				tread = max(groove, (tire == 2 ? 0.0 : block * 0.55) * step(0.06, abs(w)));
			}
			col = vec3(0.075) * (1.0 - 0.45 * tread);
			rough = 0.9 - 0.1 * tread;
			spec = 0.18;
			break;
		}
		case 6: { // Sitzbezug
			int m = int(mod(interior.a + 0.5, 4.0));
			int style = int((interior.a + 0.5) / 4.0);
			col = interior.rgb * COLOR.rgb;
			if (m == 0) {        // Stoff
				float weave = vnoise(cpos.xz * 900.0 + cpos.y * 400.0);
				col *= 0.85 + 0.2 * weave;
				rough = 0.97; spec = 0.08;
			} else if (m == 1) { // Leder
				col *= 0.92 + 0.1 * vnoise((cpos.xz + cpos.yy) * 160.0);
				rough = 0.42; spec = 0.45;
			} else if (m == 2) { // Alcantara
				col *= 0.9 + 0.12 * vnoise((cpos.xz + cpos.yy) * 300.0);
				rough = 1.0; spec = 0.05;
				col += vec3(0.06) * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
			} else {             // Carbon & Leder
				rough = 0.4; spec = 0.45;
			}
			if (style == 2) {    // gesteppt (Rautenmuster)
				vec2 q = vec2(cpos.x + cpos.z, cpos.y + cpos.z) * 13.0;
				vec2 d = abs(fract(vec2(q.x + q.y, q.x - q.y) * 0.5) - 0.5);
				float seam = 1.0 - smoothstep(0.0, 0.06, min(d.x, d.y));
				col *= 1.0 - 0.35 * seam;
			} else if (style == 1) { // Sportsitz: Mittelbahn
				float stripe = smoothstep(0.1, 0.11, abs(cpos.x - sign(cpos.x) * 0.38 * step(0.1, abs(cpos.x))));
				col = mix(col * 0.55, col, stripe);
			}
			break;
		}
		case 7: { // dunkles Glas (entfernte Autos)
			col = vec3(0.1, 0.14, 0.2);
			rough = 0.06; spec = 0.9;
			break;
		}
		case 8: { // Kunststoff (schwarz, leicht genarbt)
			col *= 0.9 + 0.12 * vnoise(cpos.xz * 300.0 + cpos.y * 200.0);
			rough = 0.62; spec = 0.3;
			dmg = true;
			break;
		}
		case 9: { // Rückfahrlicht
			col = vec3(0.85);
			emit = vec3(1.0) * lights.z * 2.5;
			rough = 0.1; spec = 0.8;
			break;
		}
		case 10: { // Innenverkleidung (Farbe des Innenraums, dunkler)
			int m = int(mod(interior.a + 0.5, 4.0));
			col = mix(vec3(0.06), interior.rgb, 0.55) * COLOR.r;
			rough = m == 1 ? 0.45 : 0.8;
			spec = 0.25;
			if (m == 3) {
				vec2 q = (cpos.xz + cpos.yy) * 260.0;
				float cw = step(0.5, fract((floor(q.x) + floor(q.y)) * 0.5));
				col = vec3(0.05 + 0.04 * cw);
				rough = 0.2; spec = 0.6;
			}
			break;
		}
		case 11: { // Carbon (Köperbindung)
			vec2 q = (cpos.xz + vec2(cpos.y)) * 120.0;
			float tw = step(0.5, fract((floor(q.x) + floor(q.y)) * 0.5));
			col = vec3(0.045 + 0.04 * tw);
			rough = 0.18; spec = 0.65; coat = 1.0; coat_rough = 0.05;
			dmg = true;
			break;
		}
		case 12: { // Felge
			int fin = int(rim.a + 0.5);
			col = rim.rgb * COLOR.r;
			if (fin == 1) { rough = 0.07; metal = 1.0; spec = 0.9; }
			else if (fin == 2) { rough = 0.7; spec = 0.3; metal = 0.2; }
			else { rough = 0.26; metal = 0.5; spec = 0.6; coat = 0.6; }
			break;
		}
		case 13: { // Bremssattel
			col = caliper_neon.rgb;
			rough = 0.3; spec = 0.55; coat = 0.6;
			break;
		}
		case 14: { // Bremsscheibe (gelocht)
			vec2 q = cpos.xz * 60.0;
			float hole = step(0.82, hash12(floor(q))) * (1.0 - smoothstep(0.2, 0.3, length(fract(q) - 0.5)));
			col = vec3(0.42) * (1.0 - 0.8 * hole);
			rough = 0.45; metal = 0.85; spec = 0.6;
			break;
		}
		case 15: { // Kühlergrill (Wabengitter)
			vec2 q = vec2(cpos.x * 26.0, (cpos.y + cpos.z) * 30.0);
			vec2 cell = vec2(q.x + 0.5 * mod(floor(q.y), 2.0), q.y);
			vec2 f = abs(fract(cell) - 0.5);
			float bar = 1.0 - smoothstep(0.32, 0.4, max(f.x, f.y));
			col = mix(vec3(0.015), COLOR.rgb, bar);
			rough = 0.55; spec = 0.35; metal = 0.3 * bar;
			break;
		}
		case 16: { // Blinker
			col = vec3(0.9, 0.5, 0.08);
			emit = vec3(1.0, 0.45, 0.05) * 0.25;
			rough = 0.1; spec = 0.8;
			break;
		}
		case 17: { // Unterboden / Radhaus
			col = vec3(0.05, 0.05, 0.055);
			rough = 0.95; spec = 0.1;
			break;
		}
		case 18: { // Instrumente / Display
			vec2 q = cpos.xz * 60.0;
			col = vec3(0.02, 0.03, 0.05);
			emit = vec3(0.25, 0.6, 1.0) * (0.25 + 0.35 * step(0.6, vnoise(q)));
			rough = 0.1; spec = 0.8;
			break;
		}
		case 19: { // Kennzeichen (weiß mit EU-Feld)
			col = vec3(0.93, 0.93, 0.9);
			float edge = COLOR.b;     // 0..1 entlang des Schilds (links -> rechts)
			if (edge < 0.1) {
				col = vec3(0.05, 0.18, 0.62);
			}
			rough = 0.4; spec = 0.4;
			break;
		}
		case 20: { // Tagfahrlicht-Streifen
			col = head_color;
			emit = head_color * (1.4 + lights.x * 1.5);
			rough = 0.1;
			break;
		}
		case 21: { // Neonröhre
			col = neon_color * 0.4;
			emit = neon_color * 4.0 * lights.w;
			rough = 0.2;
			break;
		}
		case 22: { // Spiegelglas
			col = vec3(0.6, 0.65, 0.7);
			rough = 0.02; metal = 1.0; spec = 1.0;
			break;
		}
		case 23: { // Teppich
			col = mix(vec3(0.04), interior.rgb, 0.25) * (0.85 + 0.2 * vnoise(cpos.xz * 500.0));
			rough = 1.0; spec = 0.05;
			break;
		}
		case 24: { // Motor (Metall, matt)
			rough = 0.5; metal = 0.6; spec = 0.5;
			break;
		}
		default: {
			rough = 0.55;
			break;
		}
	}
	// Schaden: Kratzer, abgeplatzter Lack, Schmutz – je nach Zone
	if (dmg) {
		float zf = smoothstep(-dims.y * 0.35, -dims.y * 0.95, cpos.z);
		float zr = smoothstep(dims.y * 0.35, dims.y * 0.95, cpos.z);
		float sl = smoothstep(-dims.x * 0.55, -dims.x * 0.98, cpos.x);
		float sr = smoothstep(dims.x * 0.55, dims.x * 0.98, cpos.x);
		float d = max(max(damage.x * zf, damage.y * zr), max(damage.z * sl, damage.w * sr));
		if (d > 0.01) {
			vec2 sp = vec2(cpos.z + cpos.x * 0.7, cpos.y);
			float s = scratches(sp * 2.2) * smoothstep(0.02, 0.35, d);
			float chip = smoothstep(0.72 - d * 0.35, 0.8 - d * 0.35, vnoise(sp * 7.0 + 3.0)) * smoothstep(0.35, 0.8, d);
			float grime = vnoise(sp * 3.0) * d;
			col = mix(col, vec3(0.62, 0.63, 0.64), s * 0.85);                 // blankes Blech in den Kratzern
			col = mix(col, vec3(0.38, 0.39, 0.4), chip * 0.9);               // Grundierung
			col *= 1.0 - grime * 0.35;
			rough = mix(rough, 0.75, max(s, chip) * 0.8 + grime * 0.3);
			coat *= 1.0 - max(s, chip);
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = coat_rough;
	EMISSION = emit;
}
