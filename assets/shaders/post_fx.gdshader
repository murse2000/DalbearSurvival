shader_type canvas_item;
render_mode unshaded;

// Full-screen post FX: bloom, chromatic aberration, impact warp, grading,
// hurt vignette, grain and a flash. Screen texture is sampled once per tap.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float bloom_strength : hint_range(0.0, 4.0) = 0.95;
uniform float bloom_quality : hint_range(0.0, 1.0) = 1.0;
uniform float aberration : hint_range(0.0, 0.04) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.94, 0.78, 1.0);
uniform float warp : hint_range(0.0, 0.5) = 0.0;
uniform float hurt : hint_range(0.0, 1.0) = 0.0;
uniform float vignette : hint_range(0.0, 1.5) = 0.62;
uniform float grain : hint_range(0.0, 0.2) = 0.022;
uniform vec4 grade_color : source_color = vec4(0.6, 0.35, 0.9, 1.0);
uniform float grade_amount : hint_range(0.0, 1.0) = 0.0;
uniform float zoom : hint_range(1.0, 1.15) = 1.0;
uniform float shock : hint_range(0.0, 1.0) = 0.0;
uniform float speed_lines : hint_range(0.0, 1.0) = 0.0;
uniform vec4 speed_color : source_color = vec4(1.0, 0.82, 0.45, 1.0);
uniform float saturation : hint_range(0.0, 1.6) = 1.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	uv = (uv - 0.5) / max(zoom, 1.0) + 0.5;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);

	// 충격과 색수차가 없는 프레임은 방향 벡터와 파동 계산을 생략한다.
	uv = 0.5 + c * (1.0 - warp * r2 * 2.4);
	float radius = sqrt(r2);
	// 가장자리 음영은 화면에 맞추고 충격파와 속도선은 짧은 변 기준으로 정원을 유지한다.
	vec2 uv_scale = SCREEN_PIXEL_SIZE / max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	vec2 centered = c / uv_scale;
	float wave_radius = 0.0;
	if (shock > 0.0 || aberration > 0.0 || speed_lines > 0.0) {
		wave_radius = length(centered);
	}
	vec2 radial = vec2(0.0);
	if (shock > 0.0 || aberration > 0.0) {
		radial = c / max(wave_radius, 0.0001);
	}
	if (shock > 0.0) {
		uv += radial * shock * 0.018 * sin(wave_radius * 34.0 - TIME * 12.0);
	}

	// radial chromatic aberration
	float ab = aberration * (0.35 + r2 * 2.2);
	vec3 col;
	if (ab > 0.0005) {
		col.r = texture(screen_texture, uv + radial * ab).r;
		col.g = texture(screen_texture, uv).g;
		col.b = texture(screen_texture, uv - radial * ab).b;
	} else {
		col = texture(screen_texture, uv).rgb;
	}

	// cheap two-ring bloom (skipped entirely when bloom is off or on mobile)
	float bloom = bloom_strength * bloom_quality;
	if (bloom > 0.001) {
		vec3 glow = vec3(0.0);
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			vec2 o = vec2(cos(a), sin(a)) * uv_scale;
			glow += texture(screen_texture, uv + o * 0.0034).rgb;
			glow += texture(screen_texture, uv + o * 0.0078).rgb * 0.65;
		}
		glow /= 13.2;
		glow = max(glow - 0.60, 0.0) * 1.75;
		col += glow * bloom;
	}

	// 속도선은 발동 중에만 계산하며 중심점에서는 각도를 구하지 않는다.
	if (speed_lines > 0.0 && wave_radius > 0.14) {
		float ang = atan(centered.y, centered.x);
		float lines = pow(max(0.0, sin(ang * 52.0 + TIME * 6.5)), 24.0);
		float line_edge = smoothstep(0.14, 0.62, wave_radius);
		col += speed_color.rgb * speed_lines * lines * line_edge * 0.55;
	}

	// punchy combo color grading
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation);

	// color grade for bosses / dawn
	col = mix(col, col * grade_color.rgb + grade_color.rgb * 0.10, grade_amount);

	// hurt edges
	float edge = smoothstep(0.38, 0.74, radius);
	col = mix(col, vec3(0.88, 0.07, 0.10), edge * hurt * 0.42);

	// vignette
	col *= mix(1.0, 0.40, smoothstep(0.32, 0.86, radius) * vignette);

	// film grain
	float n = fract(sin(dot(uv, vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * grain;

	col = mix(col, flash_color.rgb, clamp(flash, 0.0, 1.0));
	COLOR = vec4(col, 1.0);
}
