shader_type spatial;
// Crystal Sea water: a near-mirror that reflects the same sky the sky shader draws.
// The sky colour is worked out once per corner of a fine grid (vertex shader), not
// for every pixel, which keeps the sea cheap for phone graphics chips. Per pixel there
// is only one ripple texture lookup and the gold sun glint.
render_mode unshaded, cull_back;

#include "res://scripts/skycol.gdshaderinc"

uniform vec4 deep : source_color = vec4(0.05, 0.08, 0.2, 1.0);
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying vec3 refl;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 v = normalize(wpos - cam);
	vec3 r = reflect(v, vec3(0.0, 1.0, 0.0));
	r.y = max(r.y, 0.0);
	vec3 sky = min(sky_col(r, TIME), vec3(0.8)) * 0.75; // softer than the sky itself
	float fres = 0.15 + 0.65 * pow(1.0 - clamp(-v.y, 0.0, 1.0), 5.0);
	refl = mix(deep.rgb * (1.0 - dusk * 0.7), sky, fres);
}

void fragment() {
	vec2 uv = wpos.xz * vec2(0.03, 0.05);
	vec3 n1 = texture(ripples, uv + vec2(TIME * 0.02, TIME * 0.05)).xyz * 2.0 - 1.0;
	vec3 n = normalize(vec3(n1.x * 0.12, 1.0, n1.y * 0.12));
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 v = normalize(wpos - cam);
	vec3 r = reflect(v, n);
	vec3 c = refl * (1.0 + (n.x + n.z) * 0.8); // ripples catch the light
	float g = pow(max(dot(r, normalize(sun_dir)), 0.0), 220.0);
	c += vec3(0.7, 0.45, 0.25) * g * (1.0 - dusk * 0.8);
	ALBEDO = c;
}
