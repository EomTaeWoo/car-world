shader_type canvas_item;
// 자동차에 색과 얼굴을 입힌다. mask의 빨강은 차체, 초록은 앞유리와 챙(눈과 눈썹), 파랑은 그릴(입) 자리다.
// 차체의 밝은 회색(base)이 제 색이 되고, 그보다 밝게 비친 곳(하늘과 해의 반사)은 색을 입히지 않고 흰 광택으로 남긴다.
// 얼굴은 scripts/car_face.gd가 보내는 수치로 그린다. 길이의 단위는 3D 모델 단위이다.
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0);
uniform vec4 iris : source_color = vec4(0.25, 0.56, 0.84, 1.0);
uniform float tinted = 1.0;               // 0이면 차체 색이 그림에 이미 있다(등장인물)
uniform vec2 cells = vec2(3.0, 2.0);
// 칸 안의 자리(0~1)를 앞유리와 그릴의 자리(가운데가 0, 오른쪽과 위가 양수)로 바꾸는 식
uniform vec3 eyes_x; uniform vec3 eyes_y;
uniform vec3 mouth_x; uniform vec3 mouth_y;
uniform vec2 screen = vec2(0.7, 0.36);    // 앞유리와 그릴의 반폭, 반높이
uniform vec2 grille = vec2(0.5, 0.2);
uniform vec4 lids = vec4(0.0, 0.0, 1.0, 1.0);     // 윗꺼풀, 아랫꺼풀, 눈 크기, 눈동자 크기
uniform vec2 look;
uniform vec4 brow = vec4(0.0, 0.0, 0.0, 0.045);   // 높이, 기울기, 한쪽만 드는 정도, 굵기
uniform vec4 lips = vec4(0.9, 0.2, 0.0, 0.7);     // 너비, 벌림, 동그란 정도, 입꼬리
uniform vec2 extra = vec2(0.35, 0.0);             // 이, 한쪽 입꼬리
uniform vec3 mast = vec3(0.5, 0.0, 1.0);          // 안테나 밑동과 길이(칸 안 비율)
uniform vec4 mirrors; uniform vec4 cheeks;
uniform float reach = 0.27;                       // 모델 1단위의 길이(칸 안 비율)
uniform float bend = 0.0;
uniform float perk = 0.0;
uniform float cheek = 0.0;
uniform float ear_size = 238.0;                    // 옆거울이 움직이는 둘레: 1 / (0.24 * reach)²
uniform float dot_size = 0.01;                        // 화면 한 점의 크기(모델 단위). 선의 가장자리를 부드럽게 한다
uniform vec4 box = vec4(0.0, 0.0, 1.0, 1.0);      // 그림 한 칸이 놓이는 자리(왼쪽 위와 크기, px)
uniform vec4 crop = vec4(0.0, 0.0, 1.0, 1.0);     // 칸에서 자동차가 있는 부분(왼쪽, 위, 오른쪽, 아래)
uniform float ink = 0.0;                          // 1이면 만화풍의 굵은 윤곽선을 두른다(레이싱마을)
uniform float turned = 1.0;                       // 그림을 뒤집어 쓰면 -1
const float base = 0.72;

float near(vec2 at, vec2 spot, float size) {
	vec2 d = at - spot;
	return max(0.0, 1.0 - dot(d, d) / (size * size));
}

float cover(float d, float soft) {        // 거리(안쪽이 음수) → 0~1. 가장자리는 화면 한 점만큼 부드럽다
	return clamp(0.5 - d / soft, 0.0, 1.0);
}

float oval(vec2 p, vec2 r) {              // 타원까지의 거리(어림)
	float k = length(p / r);
	return (k - 1.0) * k / max(length(p / (r * r)), 0.001);
}

vec3 eye(vec3 under, vec2 p, vec3 skin, float soft) {
	float side = p.x < 0.0 ? -1.0 : 1.0;
	vec2 r = vec2(min(0.3, screen.x * 0.41), screen.y * 0.93) * lids.z;
	vec2 q = vec2(p.x - side * (r.x + 0.02), p.y + 0.01);
	float white = oval(q, r);
	float in_eye = cover(white, soft);
	vec3 c = mix(vec3(0.94, 0.97, 1.0), vec3(1.0), smoothstep(-r.y, r.y * 0.4, -q.y + 0.1));
	vec2 e = q - look + vec2(side * 0.045, 0.0);
	vec2 big = vec2(0.158, 0.19) * lids.w * (r.y / 0.335);
	c = mix(c, iris.rgb * 0.72, cover(oval(e, big), soft));
	c = mix(c, mix(iris.rgb, vec3(1.0), 0.22) , cover(oval(e + vec2(0.0, 0.02), big * 0.84), soft) * smoothstep(0.12, -0.16, e.y));
	c = mix(c, vec3(0.09, 0.07, 0.12), cover(oval(e, big * 0.62), soft));
	c = mix(c, vec3(1.0), cover(length(e - vec2(0.045, 0.075)) - 0.05 * lids.w, soft));
	c = mix(c, vec3(1.0), 0.8 * cover(length(e + vec2(0.05, 0.07)) - 0.022, soft));
	// 눈꺼풀: 위에서 내려오고, 웃으면 아래에서 볼록하게 올라온다
	float top = mix(r.y * 1.1, -r.y * 0.62, lids.x) + 0.12 * (1.0 - q.x * q.x / (r.x * r.x)) * (0.45 - lids.x) - q.y;
	float low = q.y - (mix(-r.y * 1.25, r.y * 0.62, lids.y) - 0.5 * (q.x * q.x) / r.x * lids.y);
	float lid = max(-top, -low);
	float shut = cover(-lid, soft);
	c = mix(c, vec3(0.2, 0.14, 0.2), cover(abs(lid) - 0.02, soft) * step(0.02, max(lids.x, lids.y)));
	c = mix(c, skin * (0.9 + 0.25 * q.y), shut * (1.0 - cover(abs(lid) - 0.02, soft)));
	vec3 rim = mix(under, vec3(0.2, 0.2, 0.32), 0.55 * cover(white - 0.014, soft));      // 눈을 또렷하게 하는 가는 테두리
	return mix(rim, c, in_eye);
}

vec3 brows(vec3 under, vec2 p, float soft) {
	float side = p.x < 0.0 ? -1.0 : 1.0;
	float x = abs(p.x) - screen.x * 0.44;
	float y = p.y - screen.y - 0.06 - brow.x - (side > 0.0 ? brow.z : 0.0);
	y += brow.y * x * 1.3 + x * x * 1.1;
	float half_wide = screen.x * 0.27;
	float d = length(vec2(max(abs(x) - half_wide, 0.0), y)) - brow.w * (1.0 - 0.35 * smoothstep(-half_wide, half_wide, x));
	return mix(under, vec3(0.2, 0.14, 0.16), cover(d, soft));
}

vec3 mouth(vec3 under, vec2 p, float soft) {
	float w = grille.x * 0.72 * lips.x;
	float x = p.x / w;
	float smile = lips.w * 0.12 + extra.y * 0.5 * p.x;
	float tall = grille.y * mix(0.16, 1.5, lips.y);
	// 웃는 입: 윗입술은 완만하고 아랫입술은 깊은 반달
	float curve = smile * (x * x - 0.45) * 1.1;
	float body = sqrt(max(0.0, 1.0 - x * x));
	float upper = curve + tall * 0.18 * body + grille.y * 0.22;
	float lower = curve - tall * 0.82 * body + grille.y * 0.22;
	float moon = max(max(p.y - upper, lower - p.y) * 0.9, abs(p.x) - w);
	float o = oval(p, vec2(w, max(0.03, tall * 0.55)));
	float d = mix(moon, o, lips.z);
	float inside = cover(d, soft);
	vec3 c = vec3(0.36, 0.1, 0.15);
	float bottom = mix(lower, -tall * 0.55, lips.z);
	c = mix(c, vec3(1.0, 0.5, 0.56), cover(oval(p - vec2(0.02, bottom + tall * 0.12), vec2(w * 0.58, tall * 0.34 + 0.001)), soft));
	float roof = mix(upper, tall * 0.55, lips.z);
	c = mix(c, vec3(1.0), cover(roof - tall * 0.3 * extra.x - p.y, soft) * step(0.01, extra.x) * (1.0 - lips.z));
	vec3 line = mix(under, vec3(0.28, 0.1, 0.14), cover(d - 0.022, soft));
	return mix(line, c, inside);
}

varying vec2 place;                       // 칸 안의 자리(0~1)
varying vec2 eye_at;                      // 앞유리와 그릴에서의 자리
varying vec2 mouth_at;
varying vec4 dye;                         // 노드의 modulate. COLOR를 새로 쓰면 사라지므로(고도 4) 받아 두었다가 끝에 곱한다. 잔상이 옅어진다

void vertex() {                           // 빈 둘레는 그리지 않는다. 얼굴을 그리는 만큼 여기서 아낀다
	dye = COLOR;
	vec2 at = (VERTEX - box.xy) / box.zw;
	vec4 seen = turned > 0.0 ? crop : vec4(1.0 - crop.z, crop.y, 1.0 - crop.x, crop.w);
	vec2 to = clamp(at, seen.xy, seen.zw);
	VERTEX += (to - at) * box.zw;
	UV += (to - at) * vec2(turned, 1.0) / cells;
	place = turned > 0.0 ? to : vec2(1.0 - to.x, to.y);
	vec3 here = vec3(place, 1.0);
	eye_at = vec2(dot(here, eyes_x), dot(here, eyes_y));
	mouth_at = vec2(dot(here, mouth_x), dot(here, mouth_y));
}

void fragment() {
	vec2 shift = vec2(0.0);
	if (place.y < mast.y && abs(place.x - mast.x) < 0.12) {       // 안테나는 높은 곳일수록 많이 휜다
		float high = min((mast.y - place.y) / mast.z, 1.3);
		shift.x = bend * high * high * mast.z;
	}
	vec2 a = place - mirrors.xy;
	vec2 b = place - mirrors.zw;
	shift.y = -perk * reach * max(0.0, 1.0 - min(dot(a, a), dot(b, b)) * ear_size);
	if (cheek > 0.0) {                    // 간식을 먹을 때 볼 둘레를 부풀린다
		shift += cheek * ((place - cheeks.xy) * near(place, cheeks.xy, 0.42 * reach) + (place - cheeks.zw) * near(place, cheeks.zw, 0.42 * reach));
	}
	vec2 uv = UV - shift / cells;
	COLOR = texture(TEXTURE, uv);
	vec4 part = texture(mask, uv);         // r 차체, g 눈, b 입, a 윤곽선까지(tools/art/outline.py)
	if (tinted > 0.0) {
		vec3 body = min(COLOR.rgb / base, vec3(1.05)) * paint.rgb;
		float shine = smoothstep(0.86, 1.0, min(COLOR.r, min(COLOR.g, COLOR.b)));
		COLOR.rgb = mix(COLOR.rgb, mix(body, vec3(1.0), shine * 0.85), part.r);
	}
	if (part.g > 0.02) {
		COLOR.rgb = mix(COLOR.rgb, brows(eye(COLOR.rgb, eye_at, paint.rgb, dot_size), eye_at, dot_size), part.g);
	} else if (part.b > 0.02) {
		COLOR.rgb = mix(COLOR.rgb, mouth(COLOR.rgb, mouth_at, dot_size), part.b);
	}
	if (ink > 0.0) {
		COLOR = vec4(mix(vec3(0.36, 0.24, 0.33), COLOR.rgb, COLOR.a), max(COLOR.a, part.a));
	}
	COLOR *= dye;
}
