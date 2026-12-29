shader_type canvas_item;
// 잠긴 마을: 색을 빼고 밝게 흐린다
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float gray = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	vec3 faded = mix(mix(vec3(gray), COLOR.rgb, 0.25), vec3(0.93, 0.95, 0.97), 0.45);
	COLOR.rgb = mix(COLOR.rgb, faded, amount);
}
