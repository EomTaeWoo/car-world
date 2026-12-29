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
## 산책길의 불빛: 낮(false)에는 가로등만 은은하게, 밤(true)에는 창문까지 환하게
const LANE_LIGHTS := {
	false: [[208, 62, 120, "fff2b058"], [1712, 62, 120, "fff2b058"]],
	true: [[208, 62, 230, "ffe9a070"], [1712, 62, 230, "ffe9a070"], [282, 494, 120, "ffdc8070"], [791, 494, 120, "ffdc8070"], [1129, 494, 120, "ffdc8070"], [1638, 494, 120, "ffdc8070"]],
}
## 창문과 등의 불빛: [가운데 x, y, 반지름, 색]. 화면 좌표(1920x1080)
const LIGHTS := {
	"garage": [[208, 62, 120, "fff2b058"], [1712, 62, 120, "fff2b058"], [980, 520, 300, "ffb05070"], [980, 400, 130, "ffe0a060"]],
	"racing": [[208, 62, 120, "fff2b058"], [1712, 62, 120, "fff2b058"], [1205, 590, 130, "ffd58090"]],
	"tuning": [[208, 62, 120, "fff2b058"], [1712, 62, 120, "fff2b058"], [1006, 640, 130, "ffc9ff90"], [646, 570, 90, "ffe09a90"], [600, 358, 80, "ffe08070"], [1310, 358, 80, "80d8ff70"]],
	"cinema": [[208, 62, 230, "ffe9a070"], [1712, 62, 230, "ffe9a070"], [960, 470, 420, "7f9bff60"], [960, 140, 240, "ffd86070"],
		[686, 248, 60, "fff0b078"], [781, 225, 60, "fff0b078"], [1138, 225, 60, "fff0b078"], [1233, 248, 60, "fff0b078"], [1435, 560, 150, "ffcf9070"]],
	"night": [[960, 200, 700, "8f9bff28"]],
	"study": [[208, 62, 120, "fff2b058"], [1712, 62, 120, "fff2b058"], [698, 388, 60, "fff0a045"], [1010, 388, 60, "fff0a045"], [855, 362, 130, "ffffff18"]],
}
