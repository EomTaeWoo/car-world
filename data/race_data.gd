extends RefCounted
## 레이싱마을의 수치: 씽씽 레이싱(톡톡 누르기, 길의 굽이, 겨루는 친구들)과 완주 스티커. 거리는 모두 트랙 위의 px이다.
## 무지개 레이싱의 수치는 data/rush_data.gd에 있다.

const BEND_STEP := 40.0
const REMIND := 2.5                      # 느려져 있으면 다시 알려 주는 시간(초)

## 길의 굽이: [거리, 가운데에서 위아래로 벗어난 정도(px)]. 사이는 부드럽게 잇는다. 출발선과 결승선 둘레는 곧다.
## 방향은 게임이 잡아 준다(auto-steer). 아이는 톡톡 누르기만 하면 된다
const BENDS: Array[Vector2] = [
	Vector2(1400, 0), Vector2(2500, -56), Vector2(4000, 56), Vector2(5200, 0), Vector2(6400, 0),
	Vector2(7400, 56), Vector2(8900, -56), Vector2(10300, 44), Vector2(11400, 0), Vector2(12600, 0),
	Vector2(13500, -56), Vector2(14700, 56), Vector2(15900, -56), Vector2(17200, 0),
]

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
		for i in int(CUP_LENGTH / BEND_STEP) + 2:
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
