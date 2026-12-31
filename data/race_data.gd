extends RefCounted
## 레이싱마을의 수치: 무지개 레이싱(꾹 누르기, 길의 굽이, 코인 줄·풍선·말랑 공), 씽씽 레이싱(톡톡 누르기, 겨루는 친구들), 완주 스티커.
## 거리는 모두 트랙 위의 px이다. 꾹 누르고만 있으면 출발부터 결승선까지 40초쯤 걸린다(한 판 30초~1분).

const LENGTH := 24000.0
const BEND_STEP := 40.0
const SPEED := 660.0                     # 가장 빠를 때(px/초)
const SPEED_UP := 620.0                  # 누르고 있을 때 빨라지는 정도(px/초²)
const SLOW_DOWN := 400.0                 # 떼면 천천히 멈춘다(px/초²)
const REMIND := 2.5                      # 멈춰 있으면 다시 알려 주는 시간(초)

## 길의 굽이: [거리, 가운데에서 위아래로 벗어난 정도(px)]. 사이는 부드럽게 잇는다. 출발선과 결승선 둘레는 곧다.
## 방향은 게임이 잡아 준다(auto-steer). 아이는 누르고 있기만 하면 된다
const BENDS: Array[Vector2] = [
	Vector2(1400, 0), Vector2(2500, -56), Vector2(4000, 56), Vector2(5200, 0), Vector2(6400, 0),
	Vector2(7400, 56), Vector2(8900, -56), Vector2(10300, 44), Vector2(11400, 0), Vector2(12600, 0),
	Vector2(13500, -56), Vector2(14700, 56), Vector2(15900, -56), Vector2(17200, 0), Vector2(18400, 0),
	Vector2(19500, 56), Vector2(21000, -56), Vector2(22300, 0),
]

## 무지개 길 구간이 시작하는 거리. 길 토막 자리(-1600에서 1200씩)에 맞춘다. 구간마다 2400px
const RAINBOWS: Array[float] = [2000.0, 8000.0, 14000.0, 20000.0]

## 코인 줄: 줄마다 시작하는 거리. 줄 하나에 COIN_ROW개. 모두 모으면 코인 주머니 세 칸이 차고, 그것이 미션 보상 코인 3개다(보상은 전과 같다)
const COIN_ROWS: Array[float] = [1500.0, 3300.0, 7000.0, 10300.0, 13000.0, 16000.0, 19000.0, 21000.0]
const COIN_ROW := 6
const COIN_GAP := 150.0
## 풍선: 지나가면 팡 터지며 별이 나온다. 구간 끝에는 세 개씩
const BALLOONS: Array[float] = [5480.0, 5700.0, 5920.0, 8700.0, 8920.0, 11480.0, 11700.0, 11920.0, 15200.0, 15420.0, 17480.0, 17700.0, 17920.0,
	20200.0, 20420.0, 22600.0, 22820.0, 23040.0]
## 말랑 공: 부딪치면 공이 통통 굴러가고 자동차는 살짝 느려질 뿐이다
const BALLS: Array[float] = [4700.0, 9900.0, 14600.0]
const BUMP_SLOW := 0.7                   # 부딪친 뒤의 빠르기(배)
const REACH := {"coin": 145.0, "balloon": 115.0, "ball": 130.0}      # 자동차 가운데에서 이만큼 앞에 오면 닿는다

## 구간이 끝날 때마다 칭찬 한마디
const SECTIONS: Array[Dictionary] = [
	{"at": 6000.0, "words": "우와!"}, {"at": 12000.0, "words": "잘했어요!"}, {"at": 18000.0, "words": "신난다, 조금만 더!"},
]

## 친구 자동차(rubber band): 나와 이만큼(px) 떨어진 두 자리를 천천히 오간다. 앞쪽 줄의 경찰차는 코인을 가리지 않게 살짝 뒤에 선다. 벌어지면 PULL만큼 빨리 따라붙고, 앞서면 늦춘다
const FRIENDS: Array[Dictionary] = [
	{"who": "friend_fire", "lane": 0, "behind": -230.0, "ahead": 310.0, "turn": 0.42, "from": 1.6},
	{"who": "friend_police", "lane": 2, "behind": -330.0, "ahead": -170.0, "turn": 0.34, "from": 4.4},
]
const PULL := 1.6
const FAST := 1.45                       # 친구가 나보다 빨라도 되는 정도, 느려도 되는 정도(배)
const SLOW := 0.55
const FAR := 420.0                       # 친구는 이보다 멀어지지 않는다
## 결승선 앞 이만큼부터 친구들이 먼저 가서 선 앞에서 기다리고, 내가 가까이 오면 함께 넘는다
const WAIT_FROM := 2900.0
const HURRY := 2.2                       # 먼저 가는 빠르기(내 가장 빠른 빠르기의 배)
const WAIT_AT: Array[float] = [170.0, 260.0]      # 결승선에서 이만큼 앞에 선다
const JOIN := 360.0
const JOIN_AT: Array[float] = [170.0, -120.0]     # 함께 넘을 때 나와의 거리

## 씽씽 레이싱(겨루기): 톡 누를 때마다 빨라지고, 쉬면 서서히 느려진다. 한 번에 TAP * (1 - 지금 빠르기 / TAP_MOST)만큼 빨라지고 초마다 DRAG의 비율로 줄어서,
## 1초에 두 번이면 430, 세 번이면 530, 네 번이면 600, 여섯 번이면 700쯤으로 달린다
const CUP_LENGTH := 18000.0
const CUP_STRAIGHT := 17200.0            # 여기부터 결승선까지는 곧다
const TAP := 190.0
const TAP_MOST := 1000.0
const DRAG := 0.5
const GAUGE_FULL := 660.0                # 속도 칸 여덟 개가 다 차는 빠르기
const GAUGE := 8
## 겨루는 친구: 저마다 정한 빠르기(px/초)로 달리고 내 빠르기에 맞춰 주지 않는다. 한 판마다 LUCK만큼 달라지고, 달리는 동안 WAVE만큼 빨라졌다 느려졌다 한다
const RIVALS: Array[Dictionary] = [
	{"who": "friend_fire", "lane": 0, "pace": 540.0, "turn": 0.45, "from": 0.6, "color": "f2643d"},
	{"who": "friend_police", "lane": 2, "pace": 430.0, "turn": 0.35, "from": 3.6, "color": "5b8def"},
]
const LUCK := 0.07
const WAVE := 0.24
const RIVAL_UP := 420.0                  # 출발해서 빨라지는 정도(px/초²)
const REST_AT: Array[float] = [430.0, 250.0]      # 먼저 들어온 친구는 결승선을 이만큼 지나 멈춰서 응원한다
const CATCH := 2400.0                    # 내가 들어왔을 때 더 뒤에 있던 친구는 이만큼 앞에서부터 마저 달려온다
const LAST_SPURT := 1100.0
const PASS_QUIET := 5.0                  # 앞질렀다는 말은 이만큼 쉬었다가 다시 한다(초)

## 완주 스티커. 레이싱마을의 게임을 마칠 때마다 한 장. 없는 것부터 차례로 받고, 다 모으면 또 받은 수가 는다
const STICKERS: Array[Dictionary] = [
	{"id": "flag", "name": "깃발"}, {"id": "balloon", "name": "풍선"}, {"id": "wheel", "name": "바퀴"}, {"id": "helmet", "name": "헬멧"},
	{"id": "sun", "name": "해님"}, {"id": "rocket", "name": "로켓"}, {"id": "cloud", "name": "구름"}, {"id": "wing", "name": "날개"},
]

static var _bends := PackedFloat32Array()


static func sticker(id: String) -> Texture2D:
	return load("res://assets/sprites/race_sticker_%s.svg" % id)


## 등수는 숫자 대신 트로피 개수로 보인다: 첫째 셋, 둘째 둘, 셋째도 하나
static func cups(rank: int) -> int:
	return maxi(1, 4 - rank)


## 이 거리에서 길이 가운데에서 벗어난 정도(px). 프레임마다 여러 번 물어서 표로 만들어 둔다
static func bend(at: float) -> float:
	if _bends.is_empty():
		for i in int(LENGTH / BEND_STEP) + 2:
			_bends.append(_bend(i * BEND_STEP))
	var i := clampf(at / BEND_STEP, 0.0, _bends.size() - 1.001)
	return lerpf(_bends[int(i)], _bends[int(i) + 1], i - int(i))


static func _bend(at: float) -> float:
	var i := BENDS.size() - 1
	while i >= 0 and at < BENDS[i].x:
		i -= 1
	if i < 0 or i == BENDS.size() - 1:
		return 0.0
	return lerpf(BENDS[i].y, BENDS[i + 1].y, smoothstep(BENDS[i].x, BENDS[i + 1].x, at))


## 길 위의 모든 것을 가까운 차례로: {"what", "at", "no"}
static func things() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for row in COIN_ROWS:
		for i in COIN_ROW:
			all.append({"what": "coin", "at": row + i * COIN_GAP, "no": i})
	for i in BALLOONS.size():
		all.append({"what": "balloon", "at": BALLOONS[i], "no": i})
	for i in BALLS.size():
		all.append({"what": "ball", "at": BALLS[i], "no": i})
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	return all
