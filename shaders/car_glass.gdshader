// Autoscheiben: leicht getönt (Tönung je Auto), von beiden Seiten sichtbar, Risse bei schwerem Schaden.
// UV = Auto-Koordinaten (x, z), UV2.y = Höhe (wie car.gdshader).
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform float tint = 0.0;
uniform vec4 damage = vec4(0.0);
uniform vec2 dims = vec2(0.9, 2.1);

varying vec3 cpos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	cpos = vec3(UV.x, UV2.y, UV.y);
}

void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	vec3 col = mix(vec3(0.5, 0.62, 0.72), vec3(0.03, 0.04, 0.05), tint);
	float alpha = mix(0.28, 0.93, tint) + fres * 0.4;
	// Risse (sternförmig) in den Zonen mit schwerem Schaden
	float zf = smoothstep(-dims.y * 0.1, -dims.y * 0.6, cpos.z) * damage.x;
	float zr = smoothstep(dims.y * 0.1, dims.y * 0.6, cpos.z) * damage.y;
	float zs = max(smoothstep(0.2, 0.9, -cpos.x / dims.x) * damage.z, smoothstep(0.2, 0.9, cpos.x / dims.x) * damage.w);
	float d = max(max(zf, zr), zs);
	if (d > 0.55) {
		vec2 p = vec2(cpos.x + cpos.z, cpos.y) * 3.0;
		vec2 c = floor(p) + vec2(hash12(floor(p)), hash12(floor(p) + 7.0));
		vec2 q = p - c;
		float ang = atan(q.y, q.x);
		float rays = smoothstep(0.92, 0.99, abs(sin(ang * 7.0 + hash12(floor(p)) * 6.0)));
		float ring = 1.0 - smoothstep(0.0, 0.03, abs(fract(length(q) * 4.0) - 0.5));
		float crack = max(rays, ring * 0.6) * smoothstep(0.55, 0.9, d) * (1.0 - smoothstep(0.2, 0.9, length(q)));
		col = mix(col, vec3(0.9), crack);
		alpha = max(alpha, crack * 0.9);
	}
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
	ROUGHNESS = 0.04;
	SPECULAR = 0.9;
	METALLIC = 0.1;
}
