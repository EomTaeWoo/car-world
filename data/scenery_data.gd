extends RefCounted
## 배경 움직임: 마을마다 하늘색, 구름, 새, 날리는 것, 반짝이는 불빛. scripts/scenery.gd가 그린다.
## 폰에서 끊기지 않게 한 화면에 그리는 개수를 여기서 정하고, 테스트가 상한을 지키는지 본다.

const MOST := 60                         # 한 화면에서 움직이는 그림의 상한
const PLACES := {
	"plain": {"sky": ["4db8ff", "dff5ff"], "clouds": 5, "birds": 3, "drift": ["petal", 10, ["ffffff", "ffb3d1"]]},
	"garage": {"sky": ["ffb765", "fff0cf"], "clouds": 4, "birds": 3, "drift": ["petal", 10, ["ffffff", "ffd98a"]]},
	"racing": {"sky": ["62c4ff", "ffe9e4"], "clouds": 5, "birds": 2, "drift": ["paper", 14, ["ff5a4d", "ffffff", "ffd93d"]]},
	"tuning": {"sky": ["a77bff", "ffe3f6"], "clouds": 4, "birds": 2, "drift": ["petal", 16, ["ff9fd0", "ffffff", "d3a6ff"]]},
	"cinema": {"sky": ["141b5c", "6a55c4"], "clouds": 0, "birds": 0, "drift": ["glow", 14, ["fff0a0"]], "stars": 22},
	"night": {"sky": ["141b5c", "6a55c4"], "clouds": 0, "birds": 0, "drift": ["glow", 14, ["fff0a0"]], "stars": 22},
	"study": {"sky": ["5fd0ea", "f0ffe0"], "clouds": 5, "birds": 3, "drift": ["petal", 12, ["8fdc6a", "c9ef8a"]]},
	"race": {"sky": ["4db8ff", "dff5ff"], "clouds": 5, "birds": 3},
}
## 계절마다 날리는 것(꽃잎이 날리는 곳만 바뀐다). 봄은 마을마다 제 꽃잎 색 그대로
const SEASONS := {
	"spring": {"map": ["petal", 12, ["ffb3d1", "ffffff"]]},
	"summer": {"drift": ["petal", 12, ["8fdc6a", "c9ef8a", "ffffff"]], "map": ["petal", 10, ["a5e36f", "ffffff"]]},
	"autumn": {"drift": ["petal", 16, ["ff9a3c", "f2662e", "ffd23a"]], "map": ["petal", 14, ["ff9a3c", "f2662e", "ffd23a"]]},
	"winter": {"drift": ["snow", 20, ["ffffff"]], "map": ["snow", 18, ["ffffff"]]},
}
## 불빛: [장면 타일 i, j, 바닥에서의 높이(px), 반지름, 색]. 타일은 scripts/iso.gd의 "lane"·"village"와 같다
## 산책길에서 불을 켠 집 앞 땅에 떨어지는 빛. 창문과 벽등의 번짐은 data/light_data.gd의 HOUSE_LIGHTS
const LANE_LIGHTS := [[-2.2, -2.6, 0, 230, "ffcf7060"], [-3.2, 4.4, 0, 210, "ffcf7060"], [4.4, -3.2, 0, 210, "ffcf7060"]]
## 마을 건물의 번짐. 건물 그림에 붙어서 앞뒤 순서를 함께 따른다(scripts/glow.gd)
const LIGHTS := {
	"garage": [[0.6, 1.6, 60, 200, "ffb05060"], [-1.6, -0.6, 330, 120, "ffe0a050"]],
	"racing": [[-2.0, -1.0, 90, 120, "ffd58070"]],
	"tuning": [[-1.5, 0.6, 90, 150, "ffe09a60"], [-1.2, -1.2, 470, 130, "ffe08070"], [1.0, 1.0, 60, 150, "c9ff9040"]],
	"cinema": [[-1.6, -1.6, 260, 380, "7f9bff60"], [-1.6, -1.6, 480, 200, "ffd86070"], [1.6, 1.2, 90, 170, "ffcf9080"], [-3.6, 3.4, 230, 110, "fff0b078"], [3.4, -3.6, 230, 110, "fff0b078"]],
	"night": [[-0.5, -0.5, 100, 620, "8f9bff28"]],
	"study": [[-1.6, 0.4, 90, 130, "fff0a050"]],
}
