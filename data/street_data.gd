extends RefCounted
## 산책길: 마을마다 하나씩 있는 거리. 작은 일(하루 일과), 사건 하나, 친구들의 대화, 거리에 놓인 것.
## 글은 모두 data/voice_lines.json에 있는 문장이다.

const NAME := "산책길"
const Iso := preload("res://scripts/iso.gd")
const SHAPES := preload("res://data/prop_shapes.json")      # 소품 그림의 크기와 바닥 자리(그리는 도구와 함께 쓴다)
const FRIENDS := ["bus", "fire", "police"]
const ROAM_SPEED := 190.0                # 친구들이 돌아다니는 빠르기(px/초)
const TALK_GAP := 2.3                    # 대화 한마디가 보이는 시간(초)

## 작은 일. pick은 길에 떨어진 것 줍기, water는 꽃에 물 주기, greet는 친구에게 인사하기.
## 다 하면 coins만큼 받는다. 미션을 하나 깰 때마다 REFRESH에 적힌 마을에 새 일이 생긴다(GameState.refresh_streets).
const REFRESH := {"garage": ["garage", "tuning"], "racing": ["racing", "cinema"], "study": ["study"]}
const CHORES := {
	"garage": [{"kind": "pick", "thing": "gear", "count": 3, "coins": 1, "words": "부품을 찾아 줘요!"}, {"kind": "greet", "count": 2, "coins": 1, "words": "친구에게 인사해요!"}],
	"racing": [{"kind": "pick", "thing": "coin", "count": 3, "coins": 2, "words": "코인을 주워 봐요!"}, {"kind": "greet", "count": 2, "coins": 1, "words": "친구에게 인사해요!"}],
	"tuning": [{"kind": "water", "thing": "bloom", "count": 3, "coins": 1, "words": "꽃에 물을 줘요!"}, {"kind": "greet", "count": 2, "coins": 1, "words": "친구에게 인사해요!"}],
	"cinema": [{"kind": "pick", "thing": "star", "count": 3, "coins": 1, "words": "별을 주워 봐요!"}, {"kind": "greet", "count": 2, "coins": 1, "words": "친구에게 인사해요!"}],
	"study": [{"kind": "pick", "thing": "book", "count": 3, "coins": 1, "words": "책을 주워 줘요!"}, {"kind": "water", "thing": "bloom", "count": 3, "coins": 1, "words": "꽃에 물을 줘요!"}],
}
const DONE_WORDS := {"pick": "다 주웠어요!", "water": "꽃이 예쁘게 피었어요!", "greet": "모두 인사했어요!"}
## 자리는 모두 타일 번호다(scripts/iso.gd)
const STAND := Vector2(-3, 0.85)         # 내 자동차가 들어와 서는 곳
const GUIDE_AT := Vector2(6, -3)
const HERO_AT := Vector2(3.2, 0.2)       # 사건의 주인공
const PICK_AT: Array[Vector2] = [Vector2(0, 4), Vector2(1, -3), Vector2(4, 1)]
const FLOWER_AT: Array[Vector2] = [Vector2(2, 5), Vector2(3, 3), Vector2(5, 2)]
const CORNERS: Array[Vector2] = [Vector2(-2, 2), Vector2(-2, -2), Vector2(2, -2)]      # 네거리 모퉁이

## 친구들이 다니는 길. 끝은 화면 밖이고, 다 가면 다른 길을 고른다
const ROUTES := {
	"lane": [[[15, -0.85], [-15, -0.85]], [[-0.85, -15], [-0.85, 15]], [[0.85, 15], [0.85, -15]], [[15, -0.85], [0.85, -0.85], [0.85, -15]], [[-0.85, -15], [-0.85, -0.85], [-15, -0.85]]],
	"village": [[[-14, 4.5], [-5.5, 4.5], [-5.5, -5.5], [4.5, -5.5], [4.5, -14]], [[4.5, -14], [4.5, -5.5], [-5.5, -5.5], [-5.5, 4.5], [-14, 4.5]]],
}

## 마을마다 한 번 있는 작은 사건. 도와주면 별 스티커를 받는다. 진행은 scripts/street_story.gd
const STORIES := {
	"garage": {"friend": "bus", "picture": "friend_baby"},
	"racing": {"friend": "fire", "picture": "prop_ball"},
	"tuning": {"friend": "police", "picture": "prop_kite"},
	"cinema": {"friend": "bus", "picture": "prop_lamp"},
	"study": {"friend": "police", "picture": "prop_duck"},
}
const STORY_STICKERS := 1

## 사건이 끝난 뒤 들를 때마다 나누는 이야기: [누가, 한마디]
const TALKS := {
	"garage": [["guide", "오늘은 날씨가 참 좋아요!"], ["bus", "드라이브 가기 딱 좋아!"]],
	"racing": [["fire", "오늘도 신나게 달렸어!"], ["guide", "물도 꼭 마셔요!"]],
	"tuning": [["police", "새 색깔 어때? 예쁘지?"], ["guide", "정말 잘 어울려요!"]],
	"cinema": [["bus", "밤하늘에 별이 가득해!"], ["guide", "소원을 말해 볼까요?"]],
	"study": [["fire", "이제 열까지 셀 수 있어!"], ["guide", "우와, 대단해요!"]],
}
const HELLOS := {
	"bus": ["안녕! 만나서 좋아!", "오늘도 좋은 하루!", "천천히 가자!"],
	"fire": ["안녕! 반가워!", "오늘도 힘내자!", "불을 조심해!"],
	"police": ["안녕! 잘 있었어?", "차 조심해!", "오늘도 안전 운전!"],
	"baby": ["안녕하세요!", "나랑 놀아요!", "정말 신나요!"],
}

## 거리에 놓인 것: [그림, 타일, 크기]. 산책길("lane")과 마을 화면("street"). 크기 1은 모델 1단위가 100px
const HOUSES: Array[Vector2] = [Vector2(-4, -4), Vector2(-5, 4), Vector2(4, -5)]
const TREES := {
	"lane": [["tree", Vector2(-7, -2), 1.1], ["tree", Vector2(-2, -7), 1.2], ["tree", Vector2(-8, 2), 1.15], ["tree", Vector2(2, -8), 1.1], ["bush", Vector2(-6, -3), 0.8], ["bush", Vector2(-3, 7), 0.85], ["bush", Vector2(8, -5), 0.8]],
	"street": [["tree", Vector2(-4, 8), 1.0], ["tree", Vector2(8, -4), 1.0], ["bush", Vector2(-6, 7), 0.8], ["bush", Vector2(7, -7), 0.8]],
}
const PROPS := {
	"lane": {
		"garage": [["bench", Vector2(-3, -2), 1.0], ["mailbox", Vector2(-3, 2), 0.9]],
		"racing": [["bench", Vector2(-3, -2), 1.0], ["flag", Vector2(2, -3), 0.95]],
		"tuning": [["bench", Vector2(-2, 6), 1.0], ["balloons", Vector2(2, -3), 0.95]],
		"cinema": [["bench", Vector2(-3, -2), 1.0], ["planter", Vector2(-2, 5), 1.1]],
		"study": [["bench", Vector2(2, -3), 1.0], ["mailbox", Vector2(-2, 6), 0.9]],
	},
	"street": {
		"garage": [["planter", Vector2(-2, 6.6), 1.1], ["mailbox", Vector2(6.6, -2), 0.9]],
		"racing": [["bench", Vector2(-2, 6.6), 1.0], ["planter", Vector2(6.6, -2), 1.1]],
		"tuning": [["bench", Vector2(-2, 6.6), 1.0], ["mailbox", Vector2(6.6, -2), 0.9]],
		"cinema": [["planter", Vector2(-2, 6.6), 1.1], ["bench", Vector2(6.6, -2), 1.0]],
		"study": [["mailbox", Vector2(-2, 6.6), 0.9], ["planter", Vector2(6.6, -2), 1.1]],
	},
}


## 그림의 맨 아래에서 바닥에 닿는 가운데까지(그림 높이에 대한 비율). 비스듬히 내려다봐서 바닥이 그림 안쪽에 있다
static func foot(name: String) -> float:
	if not SHAPES.data.has(name):
		return 0.0
	var v: Dictionary = SHAPES.data[name]
	return 0.5 - v.lift * cos(deg_to_rad(30.0)) * v.size[0] / v.view / v.size[1]


## 소품의 화면 폭(px). big이 1이면 모델 크기 그대로
static func wide(name: String, big := 1.0) -> float:
	return SHAPES.data[name].view * Iso.UNIT * big


static func thing(name: String) -> Texture2D:
	return load("res://assets/sprites/%s" % ("%s.svg" % name if name in ["coin", "star"] else "prop_%s.webp" % name))
