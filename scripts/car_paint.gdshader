shader_type canvas_item;
// 회색으로 그린 차체에 자동차 색을 입힌다. mask의 흰 곳이 차체다.
// 차체의 밝은 회색(base)이 제 색이 되고, 그보다 밝게 비친 곳(하늘과 해의 반사)은 색을 입히지 않고 흰 광택으로 남긴다.
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0);
const float base = 0.72;
// 간식을 먹을 때 볼 둘레를 부풀린다. 0이면 그대로다. 볼의 자리는 기쁜 얼굴 그림(3x2칸)의 칸 안 위치로, 자동차 종류가 달라도 같다
uniform float cheek = 0.0;
const vec2 cells = vec2(3.0, 2.0);
const vec2 near_cheek = vec2(0.602, 0.758);
const vec2 far_cheek = vec2(0.835, 0.65);
const float cheek_size = 0.13;

vec2 puffed(vec2 uv) {
	vec2 at = fract(uv * cells);
	vec2 a = at - near_cheek;
	vec2 b = at - far_cheek;
	return uv - cheek * (a * (1.0 - smoothstep(0.0, cheek_size, length(a))) + b * (1.0 - smoothstep(0.0, cheek_size, length(b)))) / cells;
}

void fragment() {
	vec2 uv = UV;
	if (cheek > 0.0) {
		uv = puffed(UV);
		COLOR = texture(TEXTURE, uv);
	}
	vec3 body = min(COLOR.rgb / base, vec3(1.05)) * paint.rgb;
	float shine = smoothstep(0.86, 1.0, min(COLOR.r, min(COLOR.g, COLOR.b)));
	COLOR.rgb = mix(COLOR.rgb, mix(body, vec3(1.0), shine * 0.85), texture(mask, uv).r);
}
