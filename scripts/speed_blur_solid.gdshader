shader_type canvas_item;
render_mode blend_disabled;
// speed_blur와 같지만 비치는 곳이 없는 풀밭과 아스팔트에만 쓴다. 뒤와 섞지 않아서 더 가볍다
uniform float amount = 0.0;
uniform sampler2D streaks : filter_linear, repeat_enable;

void fragment() {
	if (amount > 0.01) {
		COLOR.rgb = mix(COLOR.rgb, texture(streaks, UV).rgb, amount);
	}
}
