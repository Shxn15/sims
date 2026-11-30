// Auto-Material: Lack (Farbe je Auto als Instanz-Parameter), Chrom, Lichter, Reifen, Innenraum.
// Material-ID in UV2.x, Grundfarbe in COLOR.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

instance uniform vec3 paint : source_color = vec3(0.9, 0.35, 0.3);
instance uniform float brake_light = 0.0;
instance uniform float head_light = 0.0;
instance uniform float reverse_light = 0.0;

varying flat int mat_id;

void vertex() {
	mat_id = int(UV2.x + 0.5);
}

void fragment() {
	vec3 col = COLOR.rgb;
	float rough = 0.6;
	float spec = 0.4;
	float metal = 0.0;
	float coat = 0.0;
	vec3 emit = vec3(0.0);
	if (mat_id == 1) {          // Lack
		col = paint * COLOR.r;
		rough = 0.3;
		spec = 0.55;
		coat = 0.8;
	} else if (mat_id == 2) {   // Chrom
		rough = 0.18;
		metal = 0.9;
		spec = 0.8;
	} else if (mat_id == 3) {   // Scheinwerfer
		col = vec3(0.95, 0.95, 0.9);
		emit = vec3(1.0, 0.95, 0.82) * (0.25 + head_light * 3.5);
		rough = 0.1;
	} else if (mat_id == 4) {   // Rücklicht
		col = vec3(0.75, 0.06, 0.05);
		emit = vec3(1.0, 0.08, 0.05) * (0.15 + head_light * 0.8 + brake_light * 3.5);
		rough = 0.15;
	} else if (mat_id == 5) {   // Reifen
		rough = 0.92;
		spec = 0.15;
	} else if (mat_id == 6) {   // Innenraum-Stoff
		rough = 1.0;
		spec = 0.1;
	} else if (mat_id == 7) {   // dunkles Glas (für entfernte, geparkte Autos)
		col = vec3(0.14, 0.2, 0.28);
		rough = 0.08;
		spec = 0.85;
	} else if (mat_id == 8) {   // Kunststoff
		rough = 0.7;
		spec = 0.25;
	} else if (mat_id == 9) {   // Rückfahrlicht
		col = vec3(0.9, 0.9, 0.9);
		emit = vec3(1.0) * reverse_light * 2.5;
		rough = 0.15;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = emit;
}
