extends RefCounted
## 자동차극장: 간식과 가격, 놀 곳 세 군데, 영상의 장면.
## 가격은 1~5코인. 미션을 한 번 다시 하면 3개를 받으므로 한두 판이면 무엇이든 먹을 수 있다.

const SNACKS: Array[Dictionary] = [
	{"id": "popcorn", "name": "팝콘", "price": 1},
	{"id": "candy", "name": "사탕", "price": 1},
	{"id": "cookie", "name": "쿠키", "price": 2},
	{"id": "juice", "name": "주스", "price": 2},
	{"id": "icecream", "name": "아이스크림", "price": 3},
	{"id": "hotdog", "name": "핫도그", "price": 3},
	{"id": "donut", "name": "도넛", "price": 4},
	{"id": "cake", "name": "케이크", "price": 5},
]
const OPENS := "study"                   # 간식을 한 번 사 먹으면 열리는 마을
const BITES := 3                         # 몇 입에 먹는지

const PLACES: Array[Dictionary] = [
	{"id": "snack", "name": "간식 가게", "guide": "맛있는 간식 먹어요!", "picture": "snack_popcorn.webp", "script": "res://scripts/snack_shop.gd"},
	{"id": "album", "name": "간식 도감", "guide": "어떤 간식을 먹었나요?", "picture": "icon_album.svg", "script": "res://scripts/snack_album.gd"},
	{"id": "movie", "name": "영상 보기", "guide": "재미있는 영상을 봐요!", "picture": "icon_movie.svg", "script": "res://scripts/movie.gd"},
]

## 영상: 장면과 길이(초). 음악 한 마디 묶음(MUSIC_TIME)은 data/sound_data.gd의 movie 길이와 같다.
const MOVIE: Array[Dictionary] = [
	{"id": "dance", "time": 8.0}, {"id": "race", "time": 8.0}, {"id": "stars", "time": 8.0},
]
const BEAT := 0.5
const MUSIC_TIME := 4.0


static func find(id: String) -> Dictionary:
	return _pick(SNACKS, id)


static func place(id: String) -> Dictionary:
	return _pick(PLACES, id)


static func picture(id: String) -> Texture2D:
	return load("res://assets/sprites/snack_%s.webp" % id)


static func _pick(from: Array, id: String) -> Dictionary:
	for entry: Dictionary in from:
		if entry.id == id:
			return entry
	return {}
