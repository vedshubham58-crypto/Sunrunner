shader_type spatial;
// Crystal Sea water: a near-mirror that reflects the same sky the sky shader draws
// (worked out here, no reflection probes or screen-space passes, so it is cheap),
// with slow ripples, a gold sun glint and a darker, see-through look straight down.
render_mode unshaded, cull_back;

#include "res://scripts/skycol.gdshaderinc"

uniform vec4 deep : source_color = vec4(0.05, 0.08, 0.2, 1.0);
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * vec2(0.03, 0.05);
	vec3 n1 = texture(ripples, uv + vec2(TIME * 0.02, TIME * 0.05)).xyz * 2.0 - 1.0;
	vec3 n2 = texture(ripples, uv * 2.3 + vec2(-TIME * 0.03, TIME * 0.02)).xyz * 2.0 - 1.0;
	vec3 n = normalize(vec3((n1.x + n2.x) * 0.09, 1.0, (n1.y + n2.y) * 0.09));
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 v = normalize(wpos - cam);
	vec3 r = reflect(v, n);
	r.y = abs(r.y);
	vec3 sky = min(sky_col(r, TIME), vec3(0.8)) * 0.75; // softer than the sky itself, no blinding sun in the water
	float fres = 0.15 + 0.65 * pow(1.0 - clamp(-v.y, 0.0, 1.0), 5.0);
	vec3 c = mix(deep.rgb * (1.0 - dusk * 0.7), sky, fres);
	// gold path of light on the water towards the sun
	float g = pow(max(dot(r, normalize(sun_dir)), 0.0), 220.0);
	c += vec3(0.7, 0.45, 0.25) * g * (1.0 - dusk * 0.8);
	ALBEDO = c;
}
