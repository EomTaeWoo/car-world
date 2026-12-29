shader_type canvas_item;
// 꽃·풀·나무를 한 번에 많이 그린다. INSTANCE_CUSTOM.x는 그림 칸, y는 바람을 타는 때, z는 흔들리는 폭(px)
uniform float cells = 4.0;

void vertex() {
	float top = 1.0 - UV.y;
	VERTEX.x += sin(TIME * 1.5 + INSTANCE_CUSTOM.y * 6.28) * INSTANCE_CUSTOM.z * top * top;
	UV.x = (UV.x + INSTANCE_CUSTOM.x) / cells;
}
