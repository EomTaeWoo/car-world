extends RefCounted
## 산책길: 마을마다 하나씩 있는 거리. 작은 일(하루 일과), 사건 하나, 친구들의 대화, 거리에 놓인 것.
## 글은 모두 data/voice_lines.json에 있는 문장이다.

const NAME := "산책길"
const LANE := 1010.0                     # 내 자동차가 달리는 길
const FAR_LANE := 905.0                  # 친구들이 다니는 길
const LAWN := 778.0                      # 꽃과 소품이 놓이는 잔디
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
const PICK_AT: Array[Vector2] = [Vector2(620, 1030), Vector2(1010, 965), Vector2(1330, 1035)]
const FLOWER_AT: Array[float] = [560.0, 860.0, 1130.0]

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

## 거리에 놓인 소품: [그림, 가운데 x, 바닥 y, 폭]. 산책길("lane")과 마을 화면("street")
const PROPS := {
	"lane": {
		"garage": [["bench", 1290, 792, 230], ["mailbox", 330, 790, 95]],
		"racing": [["bench", 640, 792, 230], ["flag", 1290, 790, 130]],
		"tuning": [["bench", 1330, 792, 230], ["balloons", 330, 790, 120]],
		"cinema": [["bench", 1330, 792, 230], ["planter", 600, 792, 200]],
		"study": [["bench", 1330, 792, 230], ["mailbox", 330, 790, 95]],
	},
	"street": {
		"garage": [["planter", 1500, 792, 190], ["mailbox", 130, 780, 95]],
		"racing": [["bench", 1540, 794, 220], ["planter", 90, 792, 190]],
		"tuning": [["bench", 1530, 794, 220], ["mailbox", 120, 780, 95]],
		"cinema": [["bench", 100, 794, 220], ["planter", 1560, 792, 190]],
		"study": [["mailbox", 120, 780, 95], ["planter", 1530, 792, 190]],
	},
}


static func thing(name: String) -> Texture2D:
	return load("res://assets/sprites/%s" % ("%s.svg" % name if name in ["coin", "star"] else "prop_%s.webp" % name))
