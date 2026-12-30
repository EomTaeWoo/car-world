shader_type canvas_item;
// 바퀴 자국 한 토막: 빗살 무늬가 있고, 놓인 지 life초가 지나면 사라진다. INSTANCE_CUSTOM.x는 놓인 때, y는 무늬 칸 수
uniform float now = 0.0;
uniform float life = 6.0;
uniform float rim = 0.0;                 // 눈이 밀려 올라온 밝은 가장자리
varying flat vec2 mark;

void vertex() {
	mark = INSTANCE_CUSTOM.xy;
}

void fragment() {
	float left = clamp(1.0 - (now - mark.x) / life, 0.0, 1.0);
	float side = abs(UV.y - 0.5) * 2.0;
	float tread = step(0.42, fract(UV.x * mark.y + side * 0.7));
	float edge = 1.0 - smoothstep(0.8, 1.0, side);
	vec3 tone = mix(COLOR.rgb, vec3(1.0), rim * smoothstep(0.62, 0.8, side));
	COLOR = vec4(tone, COLOR.a * edge * (0.55 + 0.45 * tread) * min(1.0, left * 1.8));
}
