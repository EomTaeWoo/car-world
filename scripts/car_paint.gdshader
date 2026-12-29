shader_type canvas_item;
// 회색으로 그린 차체에 자동차 색을 입힌다. mask의 흰 곳이 차체다.
// 차체의 밝은 회색(base)이 제 색이 되고, 그보다 밝게 비친 곳(하늘과 해의 반사)은 색을 입히지 않고 흰 광택으로 남긴다.
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0);
const float base = 0.72;

void fragment() {
	vec3 body = min(COLOR.rgb / base, vec3(1.05)) * paint.rgb;
	float shine = smoothstep(0.86, 1.0, min(COLOR.r, min(COLOR.g, COLOR.b)));
	COLOR.rgb = mix(COLOR.rgb, mix(body, vec3(1.0), shine * 0.85), texture(mask, UV).r);
}
