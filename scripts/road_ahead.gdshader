shader_type canvas_item;
// 뒤에서 본 길: 풀밭, 연석, 길, 점선. 색만 칠한다
#include "road_ahead.gdshaderinc"

void vertex() {
	float near;
	vec2 at = seen_at(VERTEX, near);
	at.x += UV.x * 1.6;                   // 가장자리를 화면 한 점 남짓 번지게 해서 계단이 보이지 않는다
	VERTEX = at;
}

void fragment() {
	COLOR = COLOR;                        // 그림을 읽지 않는다
}
