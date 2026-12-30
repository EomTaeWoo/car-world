extends "res://scripts/race_track.gd"
## 직선 달리기: 큰 버튼을 톡톡 누르면 앞으로 달린다. 친구들은 앞서거니 뒤서거니 늘 곁에서 함께 달린다.
## 순위와 시간 제한이 없다. 쉬면 친구들도 기다려 준다.

const Cars := preload("res://data/car_data.gd")
const SIGNAL := preload("res://assets/sprites/signal.webp")
const SignalRun := preload("res://scripts/mission_signal.gd")
const BAR := Rect2(640, 190, 860, 46)

var started := false
var pushes := 0

var _friend_at: Array[float] = []
var _time := 0.0
var _idle := 0.0
var _count := ""                         # 출발 전 3, 2, 1
var _paper := Node2D.new()
var _pole := Sprite2D.new()              # 출발 신호등: 셋, 둘에 빨강, 하나에 노랑, 출발에 초록
var light := "red"


func _build() -> void:
	super()
	finish = Data.RUN_LENGTH
	for spot: Array in [["friend_fire", 0, 40.0], ["friend_police", 2, -30.0]]:
		add_friend(spot[0], spot[1])
		_friend_at.append(spot[2])
	_pole.texture = SIGNAL
	_pole.offset = Vector2(0, -327)
	_pole.scale = Vector2(0.62, 0.62)
	_pole.draw.connect(func() -> void: SignalRun.draw_lamp(_pole, light, _time))
	add_child(_pole)
	_paper.z_index = 8
	_paper.draw.connect(_draw_paper)
	add_child(_paper)


func _start() -> void:
	button.pulse = false
	say(preload("res://assets/sprites/icon_press.svg"), "톡톡 누르면 달려요!")
	await wait(0.9)
	for n: String in ["3", "2", "1"]:
		_count = n
		light = "yellow" if n == "1" else "red"
		car.crouch({"3": 0.4, "2": 0.7, "1": 1.0}[n])      # 셀수록 더 웅크린다
		Sound.speak({"3": "셋", "2": "둘", "1": "하나"}[n])
		Sound.play("beep")
		await wait(0.65)
	_count = "출발!"
	light = "green"
	Sound.speak(_count)
	Sound.layer("launch")
	car.launch()
	sparks.spray("dust", car.position - Vector2(150, 10), 7, 30.0, Vector2(-260, 0))
	started = true
	button.pulse = true
	await wait(0.8)
	_count = ""


func _push() -> void:
	if not started or finished:
		return
	pushes += 1
	velocity = minf(Data.RUN_MAX, velocity + Data.RUN_PUSH)
	_idle = 0.0
	bubble.dismiss()
	Sound.play("push")


func _process(delta: float) -> void:
	_time += delta
	if started:
		if finished:                     # 결승선을 지나 천천히 멈춘다
			velocity = maxf(0.0, velocity - 700.0 * delta)
		else:
			velocity = velocity * exp(-Data.RUN_SLOWDOWN * delta)
			if velocity < 25.0:
				velocity = 0.0
			_idle += delta
			if _idle > Data.RUN_REMIND and not bubble.visible:
				say(preload("res://assets/sprites/icon_press.svg"), "톡톡 눌러 봐요!")
		place += velocity * delta
		if not finished and place >= finish - Feel.SLOW_AHEAD:
			velocity = maxf(velocity, 620.0)     # 느리게 들어와도 결승선을 다 지나간다
			slow_motion()
		if not finished and place >= finish:
			_cross()
	for i in friends.size() if podium == null else 0:      # 시상대에 오르면 트랙을 따라가지 않는다
		if started:
			# 곁에서 앞서거니 뒤서거니. 내가 멈추면 조금 앞에서 기다린다
			var goal := place + 70.0 + sin(_time * (0.8 + i * 0.35) + i * 2.5) * 210.0
			if finished:
				goal = maxf(goal, finish + 260.0)
			var step := clampf(goal - _friend_at[i], 0.0, (velocity * 1.35 + 260.0) * delta)
			_friend_at[i] += step
			friends[i].moving = step > 0.5 * delta * 60.0
		friends[i].position.x = screen_x(_friend_at[i])
	scroll()
	_pole.position = Vector2(screen_x(560.0), 660)
	_pole.visible = place < 2400.0
	if _pole.visible:
		_pole.queue_redraw()
	_paper.queue_redraw()


func _cross() -> void:
	finished = true
	Sound.layer("cross")
	sparks.spray("star", Vector2(HOME_X + 60.0, 560), 14, 80.0)
	Burst.fire(self, Vector2(HOME_X + 60.0, 420), 30)
	await wait(1.5)
	party()


func _draw_paper() -> void:
	_pill(BAR.grow(10), Color.WHITE)
	_pill(BAR, Color("e9e4ee"))
	var t := clampf(place / finish, 0.0, 1.0)
	_pill(Rect2(BAR.position, Vector2(maxf(BAR.size.y, BAR.size.x * t), BAR.size.y)), Color("5cc94a"))
	_paper.draw_texture_rect(GATE, Rect2(BAR.end + Vector2(-60, -88), Vector2(120, 107)), false)
	_paper.draw_circle(BAR.position + Vector2(maxf(23.0, BAR.size.x * t), 23), 34.0, Color.WHITE, true, -1.0, true)
	_paper.draw_circle(BAR.position + Vector2(maxf(23.0, BAR.size.x * t), 23), 26.0, Cars.paint(GameState.car_color), true, -1.0, true)
	if _count != "":
		var font := PictureBubble.FONT
		_paper.draw_string_outline(font, Vector2(460, 560), _count, HORIZONTAL_ALIGNMENT_CENTER, 1000, 260, 50, Color.WHITE)
		_paper.draw_string(font, Vector2(460, 560), _count, HORIZONTAL_ALIGNMENT_CENTER, 1000, 260, Color("f04a3c") if _count != "출발!" else Color("3fae4a"))


func _pill(rect: Rect2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(rect.size.y / 2.0))
	box.corner_detail = 12
	_paper.draw_style_box(box, rect)
