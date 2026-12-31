// 뒤에서 본 길(무지개 레이싱)의 원근. 점의 x는 길 가운데에서 옆으로 벗어난 거리, y는 트랙 위의 거리(px)이다.
// scripts/road_ahead.gd의 spot()과 같은 식을 쓴다. 굽이도 data/rush_data.gd의 curve()와 같다.
uniform float place;                      // 카메라가 있는 거리
uniform float side;                       // 카메라가 옆으로 벗어난 거리
uniform float here;                       // place에서의 굽이와 그 기울기
uniform float slope;
uniform vec4 bends;                       // 굽이가 시작하고 다 커지는 거리, 줄기 시작하고 없어지는 거리
uniform vec4 waves;                       // 두 물결의 크기와 길이
uniform vec4 lens;                        // 지평선, 자동차가 선 높이, 카메라에서 자동차까지의 거리, 보이는 끝

float curve(float at) {
	return smoothstep(bends.x, bends.y, at) * (1.0 - smoothstep(bends.z, bends.w, at)) * (waves.x * sin(at / waves.y) + waves.z * sin(at / waves.w));
}

// 점이 화면의 어디인지. near는 가까울수록 큰 비율(자동차가 선 곳에서 1)
vec2 seen_at(vec2 point, out float near) {
	float ahead = clamp(point.y - place, -500.0, lens.w);
	near = lens.z / (lens.z + ahead);
	float last = lens.z / (lens.z + lens.w);
	float x = point.x + curve(place + ahead) - here - slope * ahead - side;
	return vec2(960.0 + x * near, lens.x + (lens.y - lens.x) * (near - last) / (1.0 - last));
}
