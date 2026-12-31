shader_type canvas_item;
// 달리기 배경의 모션 블러: 옆으로 흐려 둔 그림(track_blur)을 빠르기만큼 섞는다. 매번 여러 점을 읽어 흐리는 것보다 훨씬 가볍다
uniform float amount = 0.0;
uniform sampler2D streaks : filter_linear, repeat_enable;

void fragment() {
	if (amount > 0.01) {
		vec4 blurred = texture(streaks, UV);
		float a = mix(COLOR.a, blurred.a, amount);
		COLOR = vec4(mix(COLOR.rgb * COLOR.a, blurred.rgb * blurred.a, amount) / max(a, 0.001), a);
	}
}
