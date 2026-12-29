shader_type canvas_item;
// 달리기 배경의 모션 블러: 가로로만 흐리게. 옆으로 이어 붙이는 그림이라 끝을 넘으면 반대쪽에서 읽는다
uniform float length_px = 0.0;

void fragment() {
	if (length_px > 0.5) {
		vec4 sum = vec4(0.0);
		for (int i = -3; i <= 3; i++) {
			vec4 c = textureLod(TEXTURE, vec2(fract(UV.x + float(i) / 6.0 * length_px * TEXTURE_PIXEL_SIZE.x), UV.y), 0.0);
			sum += vec4(c.rgb * c.a, c.a);
		}
		COLOR = vec4(sum.rgb / max(sum.a, 0.001), sum.a / 7.0);
	}
}
