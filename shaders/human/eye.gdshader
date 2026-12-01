shader_type spatial;
// Augen (Sims-Stil): weiche Iris mit hellem Kranz um die große Pupille, dunkler Limbus-Ring, feine
// angedeutete Fasern, saubere Lederhaut mit Lid-Schatten oben, großer Glanzpunkt.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec3 iris_color : source_color = vec3(0.35, 0.55, 0.45);
uniform sampler2D eye_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float iris_r = 0.112;
uniform float pupil_k = 0.37;
uniform float catchlight = 1.0;

void fragment() {
	// Hornhaut-Schale des MakeHuman-Auges (blaue Scheibe im UV-Eck) weglassen
	if (distance(UV, vec2(0.933, 0.933)) < 0.075) {
		discard;
	}
	vec2 c1 = vec2(0.288, 0.708);
	vec2 c2 = vec2(0.705, 0.298);
	vec2 c = distance(UV, c1) < distance(UV, c2) ? c1 : c2;
	vec2 dv = UV - c;
	float r = length(dv) / iris_r;
	float iris = smoothstep(1.04, 0.97, r);
	float pupil = smoothstep(pupil_k + 0.035, pupil_k - 0.015, r);
	float ang = atan(dv.y, dv.x);
	float fib = 0.5 + 0.5 * sin(ang * 34.0 + 2.0 * sin(ang * 5.0));
	vec3 ic = iris_color;
	ic = mix(ic * 1.3 + vec3(0.05), ic, smoothstep(0.38, 0.72, r));      // heller Kranz innen
	ic = mix(ic, ic * 0.4, smoothstep(0.74, 1.0, r));                     // Limbus-Ring
	ic *= 0.95 + 0.07 * fib * smoothstep(0.35, 0.6, r);
	vec3 sclera = mix(vec3(0.95, 0.93, 0.92), texture(eye_tex, UV).rgb * 1.1, 0.12);
	vec3 col = mix(sclera, ic, iris);
	col = mix(col, vec3(0.015), pupil);
	// Lid-Schatten auf der oberen Augenhälfte
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	col *= 1.0 - 0.32 * smoothstep(0.05, 0.6, up);
	ALBEDO = col;
	ROUGHNESS = 0.08;
	SPECULAR = 0.5;
	// Glanzpunkt: runder Lichtfleck oben links neben der Pupille (Richtung aus dem Bildschirm in den
	// UV-Raum übertragen, damit er in beiden Augen gleich sitzt)
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 off = -dx + dy;                              // Bildschirm: links + oben
	off = normalize(off + vec2(1e-6)) * iris_r * 0.42;
	float spot = smoothstep(iris_r * 0.2, iris_r * 0.14, distance(UV, c + off));
	spot += 0.5 * smoothstep(iris_r * 0.09, iris_r * 0.05, distance(UV, c - off * 0.75));
	EMISSION = vec3(spot) * 1.4 * catchlight * iris + col * 0.05;
}
