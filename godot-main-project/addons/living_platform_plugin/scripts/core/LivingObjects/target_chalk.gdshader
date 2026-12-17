shader_type spatial;
// Stile unificato con label_chalk_lit / label_chalk.gdshaderinc del plugin delle mappe:
// stesso bianco caldo, illuminazione PBR (relief_light), filtro anti-aliasing fwidth e usura porosa.
render_mode cull_disabled, blend_mix, depth_draw_never, shadows_disabled, specular_disabled;

uniform vec4 chalk_color : source_color = vec4(0.81, 0.76, 0.69, 1.0);
uniform float chalk_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float wear : hint_range(0.0, 1.0) = 0.7;
uniform float world_scale = 0.1;
uniform float relief_light : hint_range(0.0, 1.0) = 0.78;
uniform float wobble_m = 0.005;
uniform sampler2D text_mask : filter_linear, repeat_disable;
uniform bool has_text_mask = false;

varying vec3 v_world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float noise_aa(vec2 p, float freq, float px_size) {
	float fade = 1.0 - smoothstep(0.42, 1.35, px_size * freq);
	return mix(0.5, noise(p * freq), fade);
}

vec2 rot2(vec2 p, float c, float s) {
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float fbm_aa(vec2 p, float freq, float px_size) {
	float v = 0.0;
	float a = 0.5;
	float f = freq;
	for (int i = 0; i < 5; i++) {
		v += a * noise_aa(p, f, px_size);
		p = rot2(p, 0.80, 0.60) + vec2(1.7, 9.2);
		f *= 2.13;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = noise(v_world.xz * 4.6);
	float w2 = noise(v_world.xz * 4.6 + 17.0);
	VERTEX.xz += vec2(w1 - 0.5, w2 - 0.5) * 2.2 * wobble_m * wear;
}

void fragment() {
	vec2 gp = (v_world.xz + vec2(v_world.y * 0.37, -v_world.y * 0.23)) * world_scale;
	float px_size = max(length(fwidth(gp)), 1e-4);

	float pressure = fbm_aa(gp, 1.05, px_size);
	float pressure2 = fbm_aa(gp + vec2(2.1, -1.3), 2.4, px_size);
	float scumble = fbm_aa(vec2(gp.x * 3.4, gp.y * 14.0), 1.0, px_size * 8.0);
	float scumble2 = fbm_aa(vec2(gp.x * 11.0 + 2.0, gp.y * 4.1 + 3.3), 1.0, px_size * 7.5);

	float dust = fbm_aa(gp, 10.0, px_size);
	float speckle = noise_aa(rot2(gp, 0.877, 0.479), 34.0, px_size);
	float crumbs = noise_aa(rot2(gp, -0.416, 0.909) + vec2(3.7, 1.9), 64.0, px_size);
	float micro = noise_aa(rot2(gp, 0.283, -0.959) + vec2(7.1, 4.3), 104.0, px_size);

	float fine_tex = speckle * 0.42 + micro * 0.22;
	float grain = clamp(dust * 0.36 + fine_tex + crumbs * 0.18, 0.0, 1.0);
	float pore = smoothstep(mix(0.10, 0.31, wear), mix(0.52, 0.70, wear), grain);
	float chalk_floor = mix(0.48, 0.14, wear);
	float chalk_alpha_mod = clamp(mix(chalk_floor, 0.90, pore) + crumbs * 0.10, 0.0, 1.0);
	chalk_alpha_mod *= mix(1.0, mix(0.75, 1.0, pressure * 0.5 + scumble * 0.3 + scumble2 * 0.2), wear * 0.45);
	chalk_alpha_mod = mix(1.0, chalk_alpha_mod, clamp(wear * 1.4, 0.0, 1.0));

	vec3 base = chalk_color.rgb;
	vec3 dusty = base * vec3(0.86, 0.83, 0.79);
	vec3 piled = mix(base, vec3(0.92, 0.89, 0.84), 0.25);
	vec3 col = mix(dusty, piled, smoothstep(0.30, 0.78, grain));
	vec3 chalk_col = mix(base, col, clamp(wear * 1.2, 0.0, 1.0));

	float mask_a = 1.0;
	if (has_text_mask) {
		mask_a = texture(text_mask, UV).a;
	} else {
		// Bordo piatto a gesso: nucleo pieno coerente con le scritte e margine leggermente polveroso.
		float edge_dist = abs(UV.y - 0.5) * 2.0;
		float edge_noise = (fbm_aa(gp * 1.6, 1.0, px_size * 1.6) - 0.5) * 0.24;
		mask_a = 1.0 - smoothstep(0.74 + edge_noise, 1.02 + edge_noise, edge_dist);
	}

	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = chalk_col * relief_light;
	EMISSION = chalk_col * (1.0 - relief_light) * 0.85;
	ROUGHNESS = 1.0;
	ALPHA = chalk_color.a * chalk_alpha * chalk_alpha_mod * mask_a;
}
