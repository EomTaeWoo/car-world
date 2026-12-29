extends RefCounted
## 업적 카드. count는 GameState.card_progress()가 세는 것, goal만큼 하면 카드가 금빛이 된다.

const CARDS: Array[Dictionary] = [
	{"id": "garage", "name": "정비소 박사", "count": "garage", "goal": 3, "picture": "tire_star.webp"},
	{"id": "racing", "name": "달리기 선수", "count": "racing", "goal": 2, "picture": "gate.webp"},
	{"id": "study", "name": "공부 박사", "count": "study", "goal": 3, "picture": "icon_count.svg"},
	{"id": "cars", "name": "자동차 부자", "count": "cars", "goal": 3, "picture": "icon_shop.svg"},
	{"id": "dress", "name": "멋쟁이", "count": "items", "goal": 3, "picture": "icon_paint.svg"},
	{"id": "snack", "name": "간식 박사", "count": "snacks", "goal": 8, "picture": "snack_icecream.webp"},
	{"id": "pick", "name": "모으기 대장", "count": "pick", "goal": 15, "picture": "prop_gear.webp"},
	{"id": "water", "name": "물 주기 대장", "count": "water", "goal": 12, "picture": "prop_can.webp"},
	{"id": "greet", "name": "인사 대장", "count": "greet", "goal": 15, "picture": "friend_police"},
	{"id": "helper", "name": "친구 도우미", "count": "stories", "goal": 5, "picture": "friend_baby"},
	{"id": "yard", "name": "꾸미기 대장", "count": "decor", "goal": 4, "picture": "prop_fountain.webp"},
	{"id": "travel", "name": "마을 여행가", "count": "villages", "goal": 5, "picture": "home.webp"},
]


static func find(id: String) -> Dictionary:
	for c in CARDS:
		if c.id == id:
			return c
	return {}


## 둘레가 비어 있는 그림에서 보일 부분. 등장인물은 두 칸 그림의 오른쪽(웃는 얼굴)
const CUTS := {
	"friend_bus": Rect2(735, 115, 480, 412), "friend_fire": Rect2(738, 150, 478, 375), "friend_police": Rect2(740, 155, 442, 370),
	"friend_baby": Rect2(808, 226, 306, 284),
}


static func picture(card: Dictionary) -> Texture2D:
	return load("res://assets/sprites/" + card.picture) if "." in card.picture else face(card.picture)


static func face(who: String) -> Texture2D:
	var cut := AtlasTexture.new()
	cut.atlas = load("res://assets/sprites/%s.webp" % who)
	cut.region = CUTS[who]
	return cut
