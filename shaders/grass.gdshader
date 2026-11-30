// Grashalme (MultiMesh): Farbverlauf Wurzel -> Spitze, Wind, weiche Beleuchtung.
// UV.y: 1 = Wurzel, 0 = Spitze.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec3 root_color : source_color = vec3(0.24, 0.48, 0.17);
uniform vec3 tip_color : source_color = vec3(0.62, 0.84, 0.36);
uniform float wind_strength = 0.12;
uniform float fade_start = 32.0;
uniform float fade_end = 46.0;

varying float tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float bend = pow(1.0 - UV.y, 2.0);
	float t = TIME;
	float gust = sin(t * 0.7 + origin.x * 0.05 + origin.z * 0.04) * 0.5 + 0.5;
	float sway = sin(t * 2.1 + origin.x * 0.6 + origin.z * 0.45) * (0.6 + gust * 0.6);
	vec3 offset = vec3(sway, -abs(sway) * 0.25, sway * 0.4) * wind_strength * bend;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(offset, 0.0)).xyz;
	// Halme in der Ferne schrumpfen lassen (weiches Ausblenden statt Aufploppen)
	float dist = length(origin - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float fade = 1.0 - smoothstep(fade_start, fade_end, dist);
	VERTEX.y *= fade;
	VERTEX.xz *= mix(0.4, 1.0, fade);
	// Normale nach oben biegen -> weiches, gleichmäßiges Licht wie bei Cartoon-Gras
	NORMAL = normalize(mix(NORMAL, (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.75));
	tint = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 col = mix(tip_color, root_color, smoothstep(0.0, 1.0, UV.y));
	col *= 0.88 + 0.24 * tint;
	ALBEDO = col;
	ROUGHNESS = 0.9;
	BACKLIGHT = col * 0.35;
}
