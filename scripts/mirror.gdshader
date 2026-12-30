shader_type canvas_item;
// 웅덩이에 비친 그림: 웅덩이(타원) 안에서만 보이고, 물결에 살짝 흔들린다. mask와 paint는 자동차 색(car_paint.gdshader와 같다)
uniform vec3 pools[8];                   // 가운데 x, y, 가로 반지름(무대 좌표). 세로는 절반보다 조금 납작하다
uniform int many = 0;
uniform float strength = 0.5;
uniform bool painted = false;
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0);
uniform mat4 to_stage;                   // 그림 좌표 → 무대 좌표
varying vec2 spot;

void vertex() {
	spot = (to_stage * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float inside = 0.0;
	for (int i = 0; i < many; i++) {
		float far = length((spot - pools[i].xy) / vec2(pools[i].z, pools[i].z * 0.44));
		inside = max(inside, 1.0 - smoothstep(0.8, 0.97, far));
	}
	vec2 at = UV + vec2(sin(spot.y * 0.11 + TIME * 1.8) * 2.2, 0.0) * TEXTURE_PIXEL_SIZE;
	vec4 c = texture(TEXTURE, at);
	if (painted) {
		c.rgb = mix(c.rgb, min(c.rgb / 0.72, 1.05) * paint.rgb, texture(mask, at).r);
	}
	COLOR = vec4(c.rgb * vec3(0.86, 0.94, 1.0), c.a * inside * strength);
}
