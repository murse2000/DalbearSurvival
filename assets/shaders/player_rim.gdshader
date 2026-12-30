shader_type canvas_item;
render_mode unshaded;

// 달곰의 4열 5행 시트에서 현재 프레임 안쪽의 픽셀만 참조한다.
uniform vec4 rim_color : source_color = vec4(1.0, 0.82, 0.42, 1.0);
uniform bool high_contrast = false;

void fragment() {
	float alpha = texture(TEXTURE, UV).a;
	if (alpha >= 0.99) {
		discard;
	}
	vec2 grid = vec2(4.0, 5.0);
	vec2 lower = floor(UV * grid) / grid + TEXTURE_PIXEL_SIZE * 0.5;
	vec2 upper = lower + 1.0 / grid - TEXTURE_PIXEL_SIZE;
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 dy = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
	float edge = max(texture(TEXTURE, min(UV + dx, upper)).a,
		texture(TEXTURE, max(UV - dx, lower)).a);
	edge = max(edge, texture(TEXTURE, min(UV + dy, upper)).a);
	edge = max(edge, texture(TEXTURE, max(UV - dy, lower)).a);
	COLOR = vec4(rim_color.rgb, rim_color.a * edge * (1.0 - alpha));
	// 밝은 지형에서도 흰 윤곽이 남도록 바깥에 어두운 한 픽셀을 덧댄다.
	if (high_contrast && edge < 0.5) {
		float outer = max(texture(TEXTURE, min(UV + dx * 2.0, upper)).a,
			texture(TEXTURE, max(UV - dx * 2.0, lower)).a);
		outer = max(outer, texture(TEXTURE, min(UV + dy * 2.0, upper)).a);
		outer = max(outer, texture(TEXTURE, max(UV - dy * 2.0, lower)).a);
		COLOR = vec4(0.025, 0.012, 0.045, outer * (1.0 - alpha));
	}
}
