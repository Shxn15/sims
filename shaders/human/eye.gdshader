shader_type spatial;
// Augen (CC0-MakeHuman-Augenmesh): Iris-Farbe frei wählbar, Iris-Detail aus der Textur, dunkler
// Limbus-Ring, feuchter Glanz (sehr glatte Oberfläche + fester Glanzpunkt, damit die Augen leben).
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec3 iris_color : source_color = vec3(0.35, 0.5, 0.25);
uniform sampler2D eye_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float iris_r = 0.112;
uniform float pupil_r = 0.036;
uniform float catchlight = 1.0;

void fragment() {
	// Die Hornhaut-Schale des MakeHuman-Auges liegt im UV-Eck (blaue Scheibe) -> weglassen,
	// der Glanz kommt direkt vom Augapfel.
	if (distance(UV, vec2(0.933, 0.933)) < 0.075) {
		discard;
	}
	vec3 tex = texture(eye_tex, UV).rgb;
	vec2 c1 = vec2(0.288, 0.708);
	vec2 c2 = vec2(0.705, 0.298);
	float d = min(distance(UV, c1), distance(UV, c2));
	float iris = smoothstep(iris_r + 0.006, iris_r - 0.004, d);
	float pupil = smoothstep(pupil_r + 0.004, pupil_r - 0.002, d);
	float lum = dot(tex, vec3(0.3, 0.59, 0.11));
	float fib = clamp(lum * 3.2, 0.25, 1.5);
	vec3 ic = iris_color * fib;
	ic *= mix(0.55, 1.0, smoothstep(iris_r, iris_r * 0.72, d));           // Limbus-Ring
	ic = mix(ic, ic * 1.35 + vec3(0.04, 0.03, 0.0), smoothstep(pupil_r * 2.2, pupil_r, d) * 0.6); // heller Kranz
	vec3 sclera = mix(vec3(0.9, 0.88, 0.86), tex * 1.1, 0.4);
	vec3 col = mix(sclera, ic, iris);
	col = mix(col, vec3(0.01), pupil);
	ALBEDO = col;
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.02;
	// Glanzpunkt: Reflexion einer gedachten Softbox oben links vor der Figur
	vec3 r = reflect(-VIEW, NORMAL);
	vec3 L = normalize(vec3(-0.35, 0.45, 1.0));
	float spot = smoothstep(0.986, 0.996, dot(r, L));
	EMISSION = vec3(spot) * 2.2 * catchlight + col * 0.06;
}
