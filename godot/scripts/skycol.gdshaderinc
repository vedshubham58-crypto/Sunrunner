// Shared by sky.gdshader and water.gdshader (the sea reflects the same sky).
uniform vec4 zen : source_color = vec4(0.06, 0.1, 0.26, 1.0);
uniform vec4 up : source_color = vec4(0.23, 0.18, 0.43, 1.0);
uniform vec4 mid : source_color = vec4(0.72, 0.31, 0.48, 1.0);
uniform vec4 hor : source_color = vec4(1.0, 0.68, 0.39, 1.0);
uniform vec3 sun_dir = vec3(0.0, 0.1, -1.0);
uniform float dusk = 0.0;
uniform float aurora = 0.0; // Crystal Sea: green-cyan ribbons high up


float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

vec3 sky_col(vec3 d, float t_sec) {
	float h = d.y;
	vec3 sd = normalize(sun_dir);
	vec3 c;
	if (h < 0.0) {
		c = hor.rgb * 0.85;
	} else {
		float t = pow(h, 0.55);
		c = mix(hor.rgb, mid.rgb, smoothstep(0.0, 0.18, t));
		c = mix(c, up.rgb, smoothstep(0.18, 0.5, t));
		c = mix(c, zen.rgb, smoothstep(0.5, 1.0, t));
	}
	float sdot = max(dot(d, sd), 0.0);
	// warm glow around the sun, wide and low
	float halo = pow(sdot, 14.0) * 0.45 + pow(sdot, 120.0) * 0.9;
	c += vec3(1.0, 0.55, 0.25) * halo * (1.0 - h * 0.6);
	// cirrus streaks
	if (h > 0.01) {
		vec2 uv = d.xz / (h + 0.12);
		float n = fbm(uv * vec2(1.2, 5.0) + vec2(3.0, 0.0));
		float cl = smoothstep(0.55, 0.85, n) * smoothstep(0.01, 0.12, h) * (1.0 - smoothstep(0.4, 0.8, h));
		vec3 cc = mix(vec3(1.0, 0.62, 0.5), vec3(1.0, 0.85, 0.6), pow(sdot, 4.0));
		c = mix(c, cc * (0.7 + 0.6 * pow(sdot, 6.0)), cl * 0.55);
	}
	// aurora ribbons (Crystal Sea)
	if (aurora > 0.0 && h > 0.05) {
		vec2 au = d.xz / (h + 0.25);
		float wave = -au.y * 4.5 + au.x * 0.6 + fbm(au * 0.9) * 2.5;
		float band = sin(wave);
		float rib = pow(smoothstep(0.55, 1.0, band), 2.0) * smoothstep(0.1, 0.3, h) * (1.0 - smoothstep(0.5, 0.85, h));
		// curtain rays: thin vertical streaks along each ribbon
		float flick = 0.45 + 0.55 * (0.5 + 0.5 * sin(au.x * 22.0 + fbm(au * 2.5) * 7.0));
		vec3 ac = mix(vec3(0.25, 1.0, 0.6), vec3(0.55, 0.45, 1.0), smoothstep(0.2, 0.6, h));
		c += ac * rib * flick * aurora * 0.8 * (0.8 + 0.6 * dusk);
	}
	// dusk: darker, redder, sun sinks under the horizon
	vec3 night = mix(vec3(0.03, 0.03, 0.09), vec3(0.35, 0.08, 0.16), smoothstep(0.25, -0.02, h));
	c = mix(c, night + c * 0.15, smoothstep(0.35, 1.0, dusk));
	// sun disc
	float disc = smoothstep(0.9993, 0.9997, sdot);
	c += vec3(4.0, 2.6, 1.4) * disc * step(0.0, h + 0.002);
	return c;
}
