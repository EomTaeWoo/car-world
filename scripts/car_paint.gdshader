shader_type canvas_item;
// 흰 차체에만 자동차 색을 입힌다. mask의 흰 곳이 차체다.
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0);

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, COLOR.rgb * paint.rgb * 1.08, texture(mask, UV).r);
}
