shader_type canvas_item;
// 뒤에서 본 길가에 서 있는 그림(나무와 꽃). 점은 발밑 자리이고, 모서리는 그림판(rush_props)에서의 자리로 안다. 크기는 COLOR.r * 4
#include "road_ahead.gdshaderinc"
uniform vec2 cells = vec2(5.0, 3.0);
uniform float cell_size = 384.0;
uniform float feet = 340.0;

void vertex() {
	float near;
	float ahead = VERTEX.y - place;
	float grown = smoothstep(lens.w, lens.w * 0.86, ahead) * step(-480.0, ahead);      // 지평선에서 자라나듯 나타난다
	vec2 corner = fract(UV * cells);
	VERTEX = seen_at(VERTEX, near) + (corner * cell_size - vec2(cell_size * 0.5, feet)) * near * COLOR.r * 4.0 * grown;
	COLOR = vec4(1.0);
}
