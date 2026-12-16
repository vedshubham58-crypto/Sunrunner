shader_type spatial;
// Crystals: dark glassy body, a glow that rises from the base, bright facet edges
// facing away from the light (fresnel) and a sharp sun sparkle. Cheap: no textures.
render_mode specular_schlick_ggx;

uniform vec4 base : source_color = vec4(0.6, 0.9, 1.0, 1.0);
uniform vec4 glow : source_color = vec4(0.1, 0.5, 0.8, 1.0);

varying float wy;

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float rise = 1.0 - smoothstep(-2.0, 28.0, wy);
	ALBEDO = base.rgb * 0.55;
	METALLIC = 0.25;
	ROUGHNESS = 0.12;
	SPECULAR = 0.9;
	EMISSION = glow.rgb * (0.35 + rise * 0.9) + base.rgb * fres * 1.3;
}
