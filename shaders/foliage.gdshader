// Laub für Bäume und Büsche: Farbvariation, Wind, Lichtdurchlässigkeit (Backlight).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 color_dark : source_color = vec3(0.24, 0.50, 0.20);
uniform vec3 color_light : source_color = vec3(0.50, 0.76, 0.30);
uniform float wind_strength = 0.06;
uniform float translucency = 0.45;

varying vec3 world_pos;
varying vec3 world_nrm;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1, 0, 0));
	float n010 = hash13(i + vec3(0, 1, 0));
	float n110 = hash13(i + vec3(1, 1, 0));
	float n001 = hash13(i + vec3(0, 0, 1));
	float n101 = hash13(i + vec3(1, 0, 1));
	float n011 = hash13(i + vec3(0, 1, 1));
	float n111 = hash13(i + vec3(1, 1, 1));
	return mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
			mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float t = TIME;
	float sway = sin(t * 1.25 + origin.x * 0.31 + origin.z * 0.23) * 0.65 + sin(t * 2.9 + wp.x * 0.9 + wp.y * 0.7) * 0.35;
	float h = max(wp.y - origin.y + 0.5, 0.0);
	vec3 offset = vec3(sway, 0.0, sway * 0.6) * wind_strength * h;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(offset, 0.0)).xyz;
	world_pos = wp;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = vnoise3(world_pos * 1.7) * 0.65 + vnoise3(world_pos * 5.3) * 0.35;
	vec3 col = mix(color_dark, color_light, smoothstep(0.25, 0.8, n));
	col *= mix(0.78, 1.12, clamp(world_nrm.y * 0.5 + 0.5, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	BACKLIGHT = col * translucency;
}
