// Material für Test-/Kletterobjekte: Pastellfarbe mit dezentem Meter-Raster (triplanar, Weltkoordinaten).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(1.0, 0.55, 0.45);
uniform float line_strength : hint_range(0.0, 1.0) = 0.16;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.7;

varying vec3 world_pos;
varying vec3 world_nrm;

float grid_line(vec2 coord, float width) {
	vec2 fw = max(fwidth(coord), vec2(1e-5));
	vec2 d = abs(fract(coord - 0.5) - 0.5);
	vec2 l = 1.0 - smoothstep(vec2(width) - fw, vec2(width) + fw, d);
	l *= clamp(1.0 - (fw - width) * 2.0, 0.0, 1.0);
	return max(l.x, l.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = abs(world_nrm);
	w = pow(w, vec3(6.0));
	w /= (w.x + w.y + w.z);
	float g1 = grid_line(world_pos.zy, 0.01) * w.x + grid_line(world_pos.xz, 0.01) * w.y + grid_line(world_pos.xy, 0.01) * w.z;
	float g2 = grid_line(world_pos.zy * 4.0, 0.025) * w.x + grid_line(world_pos.xz * 4.0, 0.025) * w.y + grid_line(world_pos.xy * 4.0, 0.025) * w.z;
	vec3 col = base_color;
	col *= 1.0 - g1 * line_strength - g2 * line_strength * 0.25;
	col *= 0.93 + 0.09 * smoothstep(0.4, 1.0, world_nrm.y);
	ALBEDO = col;
	ROUGHNESS = roughness_value;
	SPECULAR = 0.45;
}
