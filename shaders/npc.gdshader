// Fußgänger: ein gemeinsames Mesh pro Geschlecht, Farben je Person als Instanz-Parameter.
// UV2.x = Farbfach (0 = feste Vertexfarbe, 1 Haut, 2 Oberteil, 3 Hose, 4 Haare, 5 Schuhe, 6 Akzent, 7 Brauen)
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

instance uniform vec3 skin_col : source_color = vec3(0.9, 0.71, 0.59);
instance uniform vec3 shirt_col : source_color = vec3(0.45, 0.6, 0.85);
instance uniform vec3 pants_col : source_color = vec3(0.3, 0.35, 0.5);
instance uniform vec3 hair_col : source_color = vec3(0.3, 0.2, 0.15);
instance uniform vec3 shoe_col : source_color = vec3(0.95, 0.95, 0.94);
instance uniform vec3 accent_col : source_color = vec3(0.9, 0.5, 0.6);

varying flat int slot;

void vertex() {
	slot = int(UV2.x + 0.5);
}

void fragment() {
	vec3 col = COLOR.rgb;
	float rough = 0.7;
	if (slot == 1) {
		col = skin_col;
		rough = 0.55;
	} else if (slot == 2) {
		col = shirt_col;
		rough = 0.9;
	} else if (slot == 3) {
		col = pants_col;
		rough = 0.85;
	} else if (slot == 4) {
		col = hair_col;
		rough = 0.45;
	} else if (slot == 5) {
		col = shoe_col;
		rough = 0.55;
	} else if (slot == 6) {
		col = accent_col;
		rough = 0.6;
	} else if (slot == 7) {
		col = hair_col * 0.72;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	RIM = 0.22;
	RIM_TINT = 0.55;
}
