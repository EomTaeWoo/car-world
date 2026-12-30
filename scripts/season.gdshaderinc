// 계절 옷: 그림 한 장으로 네 계절을 낸다. 풀빛인 곳만 골라, 겨울에는 해가 닿는 위쪽에 눈이 쌓이고 가을에는 물이 든다.
// season은 0 그대로, 1 겨울, 2 가을. light는 눈이 쌓이기 시작하는 밝기로, 밤 그림은 어두워서 낮다.
// road는 모랫길에 눈이 덮이는 정도, leaf는 짙은 풀빛(나뭇잎)도 바뀌는 정도. 대표색이 초록인 공부마을 건물은 0으로 지킨다.
vec3 season_dress(vec3 c, int season, float light, float road, float leaf) {
	if (season == 0) {
		return c;
	}
	float green = clamp((c.g - max(c.r, c.b)) * 5.0, 0.0, 1.0);
	float lit = dot(c, vec3(0.3, 0.6, 0.1)) / light;
	if (season == 1) {
		float day = smoothstep(0.3, 0.6, light);
		float sand = (c.r - c.b) * step(c.g, c.r) * step(0.7, c.g);
		c = mix(c, vec3(0.93, 0.95, 0.99) * min(1.0, lit * 0.7), road * smoothstep(0.08, 0.16, sand) * (1.0 - smoothstep(0.36, 0.46, sand)));
		vec3 white = mix(vec3(0.5, 0.56, 0.86), vec3(0.88, 0.94, 1.0), day) * min(1.0, lit * 0.62 + 0.34);
		return mix(c, white, green * mix(0.25 * leaf, 0.96, smoothstep(0.82, 1.1, lit)));
	}
	vec3 gold = mix(vec3(1.5, 0.8, 0.2), vec3(1.1, 0.9, 0.36), smoothstep(0.85, 1.15, lit)) * c.g;
	return mix(c, gold, green * mix(0.86 * leaf, 0.5, smoothstep(0.9, 1.15, lit)));
}
