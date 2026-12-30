shader_type canvas_item;
render_mode unshaded;

// CharacterData.Face 순서에 맞춰 32×36 보행 프레임의 눈과 입을 그린다.
uniform int expression = 0;
uniform vec4 ink : source_color = vec4(0.153, 0.110, 0.208, 1.0);
uniform vec4 gold : source_color = vec4(1.0, 0.803, 0.329, 1.0);
uniform vec4 tongue : source_color = vec4(1.0, 0.459, 0.565, 1.0);
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 cell = vec2(32.0, 36.0);
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	vec2 frame = floor(pixel / cell);
	vec2 pos = pixel - frame * cell;
	// 1·3번째 걸음은 몸 전체가 한 칸 올라간다. 좌우 반전은 시트 UV를 따른다.
	float step_up = mod(frame.x, 2.0);
	float dy = pos.y - 14.0 + step_up;
	float center = 16.0 + 3.0 * frame.y;
	// 옆모습은 보이는 눈 전체가 코 왼쪽에 있어 눈 안에서 방향이 바뀌지 않는다.
	float side = (frame.y == 2.0 || pos.x < center) ? -1.0 : 1.0;
	float dx = pos.x - (frame.y == 2.0 ? 21.0 : center + side * 6.0);
	float x = abs(dx);
	float y = abs(dy);
	if (expression > 0 && frame.y < 3.0 && x <= 2.0 && y <= 2.0) {
		// 눈 위쪽 모서리의 별과 날개 장식을 보존한다.
		bool star_tip = pos.x == 11.0 && dy == -2.0 && frame.y == 0.0
				&& distance(texture(TEXTURE, (frame * cell + vec2(11.5, 11.5 - step_up)) * TEXTURE_PIXEL_SIZE).rgb, ink.rgb) < 0.05;
		if (!star_tip && (x + y <= 3.0 || (dy > 0.0 && x == 2.0))) {
			vec2 fur_uv = (frame * cell + vec2(16.5, 11.5 - step_up)) * TEXTURE_PIXEL_SIZE;
			vec4 paint = texture(TEXTURE, fur_uv);
			if ((expression == 1 || expression == 6) && dy == 1.0) {
				paint = ink;
			} else if (expression == 2 && (dy == x - 1.0 || dy == x)) {
				paint = ink;
			} else if (expression == 3 && (dx * side == y - 1.0 || dx * side == y)) {
				paint = ink;
			} else if (expression == 4) {
				paint = ink;
				if (x + y <= 1.0) {
					paint = x + y == 0.0 ? vec4(1.0) : gold;
				}
			} else if (expression == 5 && dy >= 0.0 && dy <= 1.0 && x <= 1.0) {
				paint = ink;
			}
			COLOR = paint * tint;
		}
	}
	// 옆모습에서는 코가 얼굴 중심보다 다섯 칸 더 앞에 있다.
	if (frame.y < 3.0 && expression >= 2) {
		float nose = frame.y == 2.0 ? 27.0 : center;
		float mx = abs(pos.x - nose);
		float my = pos.y + step_up - 19.0;
		if (mx <= 2.0 && abs(my) <= 2.0 && mx + abs(my) <= 3.0) {
			// 입가의 밝은 털색을 그대로 가져와 캐릭터마다 다른 배색을 유지한다.
			vec2 sample_pos = vec2(nose - 2.5, 18.5 - step_up);
			vec4 mouth = texture(TEXTURE, (frame * cell + sample_pos) * TEXTURE_PIXEL_SIZE);
			if (expression == 3) {
				if (my == mx - 1.0) {
					mouth = ink;
				}
			} else if (expression == 5) {
				if (my == 0.0 && mx <= 1.0) {
					mouth = ink;
				}
			} else if (expression == 6) {
				if (mx <= 1.0 && abs(my) + mx <= 2.0) {
					mouth = my == 1.0 && mx == 0.0 ? tongue : ink;
				}
			} else if (my >= -1.0 && mx + my <= 3.0) {
				mouth = my == 1.0 && mx <= 1.0 ? tongue : ink;
			}
			COLOR = mouth * tint;
		}
	}
}
