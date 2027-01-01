extends RefCounted
## 무지개 레이싱(뒤에서 보며 차선을 옮기는 달리기)의 수치. 거리의 단위는 자동차 자리에서의 화면 px이다.
## 자동차는 저절로 달린다. 아이는 왼쪽과 오른쪽으로 옮기기만 한다. 번개를 먹지 않으면 LIMIT보다 조금 늦고, 두세 개만 먹어도 시간 안에 들어온다.

const PIECE := 2400.0                    # 길 한 토막. 무지개 길과 문은 토막에 맞춰 놓인다
const LENGTH := PIECE * 18.0
const LANE := 400.0                      # 차선의 폭. 차선은 -1(왼쪽), 0, 1(오른쪽)
const ROAD := 640.0                      # 길 가운데에서 연석까지
const SPEED := 900.0                     # 가장 빠를 때(px/초)
const RAINBOW_SPEED := 1100.0            # 무지개 길에서
const SPEED_UP := 700.0                  # 빨라지는 정도(px/초²)
const SHIFT := 0.32                      # 옆 차선으로 옮기는 데 걸리는 시간(초)
const REMIND := 6.0                      # 이만큼 누르지 않으면 손이 나와 다시 알려 준다(초)
const REACH := 235.0                     # 옆으로 이 안에 있으면 닿는다
const TOUCH_AHEAD := 90.0                # 자동차 앞으로 이만큼 앞에서 닿는다
const BUMP_SLOW := 0.45                  # 장애물에 부딪친 뒤의 빠르기(배). 곧 다시 빨라진다

## 시간 안에 달리기. 다 되어도 끝나지 않는다: 끝까지 달리고 보상도 같다. 시간 안에 들어온 기록만 랭킹에 오른다
const LIMIT := 45.0                      # 초
const HURRY := 10.0                      # 이만큼 남으면 시계가 콩콩 뛴다
const TOP := 5                           # 랭킹에 보이는 등수
## 처음부터 랭킹에 있는 친구들의 기록(초). 빠른 차례
const RECORDS: Array[Dictionary] = [{"who": "friend_police", "time": 37.0}, {"who": "friend_fire", "time": 40.0}, {"who": "friend_bus", "time": 43.0}]

## 번개(스피드 아이템): 먹으면 BOOST_TIME초 동안 BOOST_SPEED로 달리고, 그동안은 장애물에 부딪쳐도 느려지지 않는다
const BOOST_SPEED := 1650.0
const BOOST_UP := 2600.0                 # 빨라지는 정도(px/초²)
const BOOST_TIME := 2.0
## [이 별 줄 다음에(0부터), 차선]. 줄과 줄의 가운데에 놓이고, 앞뒤 별 줄에서 한 칸 안이다. 첫 번개는 별 줄과 같은 차선이라 저절로 만난다
const BOLTS: Array[Array] = [[0, 1], [2, -1], [4, 1], [6, -1], [8, 1], [10, 1], [12, -1], [14, 1], [16, -1]]
const BOLT_CALL := 2600.0                # 첫 번개가 이만큼 가까워지면 무엇인지 알려 준다

## 길의 굽이: [시작, 다 커지는 곳, 줄기 시작, 없어지는 곳]과 두 물결의 [크기, 길이]
const BENDS := [2400.0, 7000.0, LENGTH - 9000.0, LENGTH - 5000.0]
const WAVES := [620.0, 2700.0, 170.0, 1500.0]

## 무지개 길 구간이 시작하는 거리. 토막 하나씩. 들어가는 곳에 무지개 문이 선다
const RAINBOWS: Array[float] = [PIECE * 3.0, PIECE * 7.0, PIECE * 11.0, PIECE * 15.0]

## 별 줄: 줄마다 STAR_ROW개. 앞 줄과 차선이 많아야 한 칸 다르다.
const FIRST_ROW := 2700.0
const ROW_GAP := 2050.0
const STAR_ROW := 4
const STAR_GAP := 230.0
## 줄마다 [별이 있는 차선, 막힌 차선들]. 막힌 차선이 있어도 별을 따라가면 늘 지나갈 수 있다. 처음 두 줄에는 장애물이 없다
const ROWS: Array[Array] = [
	[1, []], [0, []], [-1, [0]], [0, [-1]], [1, [0]], [0, [1, -1]], [0, [1]], [-1, [0, 1]], [0, [-1]], [1, [0, -1]],
	[1, [-1]], [0, [1, -1]], [-1, [0]], [-1, [0, 1]], [0, [-1, 1]], [1, [0]], [0, [1, -1]], [0, []],
]
const BLOCK_KINDS: Array[String] = ["rocks", "tires"]

## 구간이 끝날 때마다 칭찬 한마디
const SECTIONS: Array[Dictionary] = [
	{"at": LENGTH * 0.27, "words": "우와!"}, {"at": LENGTH * 0.52, "words": "잘했어요!"}, {"at": LENGTH * 0.78, "words": "신난다, 조금만 더!"},
]

## 결승선 너머에서 기다리는 친구들. at은 결승선에서 지난 거리
const FRIENDS: Array[Dictionary] = [{"who": "friend_fire", "lane": -1.12, "at": 860.0}, {"who": "friend_police", "lane": 1.12, "at": 860.0}]
const STOP_AT := 800.0                   # 나는 결승선을 이만큼 지나 친구들 사이에 멈춘다

## 길가: 그림판(rush_props)의 칸과 크기. 번갈아 심는다
const CELLS := {"tree": 0, "tree2": 1, "lolly": 2, "bush": 3, "flowers": 4, "rocks": 5, "tires": 6, "boulder": 7, "balloons": 8, "stand": 9, "star": 10, "tent": 11, "mill": 12, "bolt": 13}
const ROADSIDE: Array[Array] = [         # [종류, 크기(1이면 그림판 그대로), 길가에서 떨어진 거리]
	["tree", 2.1, 420.0], ["flowers", 0.9, 120.0], ["bush", 1.1, 190.0], ["lolly", 2.2, 520.0], ["flowers", 1.0, 210.0], ["tree2", 2.0, 360.0],
	["stand", 2.3, 560.0], ["flowers", 0.85, 130.0], ["tree", 1.8, 700.0], ["bush", 1.3, 260.0], ["balloons", 1.7, 330.0], ["lolly", 1.9, 420.0], ["flowers", 1.0, 150.0],
	["boulder", 1.7, 480.0], ["tree2", 2.3, 620.0], ["bush", 1.0, 170.0], ["tent", 2.6, 640.0], ["flowers", 0.95, 140.0], ["tree", 2.0, 380.0], ["mill", 2.8, 700.0], ["flowers", 1.0, 220.0], ["lolly", 2.0, 460.0],
]
const ROADSIDE_GAP := 400.0


## 이 거리에서 길 가운데가 옆으로 벗어난 정도. road_ahead.gdshader와 같은 식
static func curve(at: float) -> float:
	return smoothstep(BENDS[0], BENDS[1], at) * (1.0 - smoothstep(BENDS[2], BENDS[3], at)) * (WAVES[0] * sin(at / WAVES[1]) + WAVES[2] * sin(at / WAVES[3]))


static func slope(at: float) -> float:
	return (curve(at + 5.0) - curve(at - 5.0)) / 10.0


static func is_rainbow(at: float) -> bool:
	return RAINBOWS.any(func(from: float) -> bool: return at >= from and at < from + PIECE)


## 길 위의 모든 것을 가까운 차례로: {"what": "star", "bolt"나 장애물의 종류, "at", "lane", "row", "no"}
static func things() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for i in ROWS.size():
		var middle := FIRST_ROW + ROW_GAP * i
		for n in STAR_ROW:
			all.append({"what": "star", "at": middle + (n - (STAR_ROW - 1) / 2.0) * STAR_GAP, "lane": ROWS[i][0], "row": i, "no": n})
		for lane: int in ROWS[i][1]:
			all.append({"what": BLOCK_KINDS[i / 2 % 2], "at": middle, "lane": lane, "row": i, "no": 0})
	for b: Array in BOLTS:
		all.append({"what": "bolt", "at": FIRST_ROW + ROW_GAP * (b[0] + 0.5), "lane": b[1], "row": b[0], "no": 0})
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	return all


static func stars() -> int:
	return ROWS.size() * STAR_ROW


## 랭킹: 친구들과 내 기록을 빠른 차례로 TOP줄까지. 같은 시간이면 내가 앞. mine은 GameState.run_times
static func ranking(mine: Array) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for one: Dictionary in mine:
		all.append(one.merged({"who": "me"}))
	all.append_array(RECORDS)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time or a.time == b.time and a.who == "me" and b.who != "me")
	return all.slice(0, TOP)
