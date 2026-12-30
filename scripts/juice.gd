extends RefCounted
## 손맛 도우미: 무엇이든 말랑하게 눌렀다 펴 준다(squash and stretch). 넓이가 비슷하게 남도록 가로가 늘면 세로가 준다.
## 원래 크기를 기억해 두므로, 출렁이는 도중에 다시 불러도 크기가 어긋나지 않는다.

const Data := preload("res://data/juice_data.gd")


## 눌렸다가 늘어나고 제자리로 돌아온다. how_much가 양수면 납작하게, 음수면 길쭉하게 시작한다
static func squash(what: Node, how_much := 0.16, seconds := Data.SQUASH_TIME) -> Tween:
	var rest := settle(what)
	how_much = clampf(how_much, -Data.SQUASH_MOST, Data.SQUASH_MOST)
	what.set_meta("rest", rest)
	var tween := what.create_tween()
	what.set_meta("squash", tween)
	for step: Array in [[how_much, 0.22], [-how_much * 0.6, 0.28], [how_much * 0.25, 0.25], [0.0, 0.25]]:
		tween.tween_property(what, "scale", rest * Vector2(1.0 + step[0], 1.0 - step[0]), seconds * step[1]).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		what.remove_meta("rest")
		what.remove_meta("squash"))
	return tween


## 출렁이던 것을 멈추고 원래 크기로 되돌린다. 원래 크기를 돌려준다
static func settle(what: Node) -> Vector2:
	if what.has_meta("squash"):
		(what.get_meta("squash") as Tween).kill()
		what.scale = what.get_meta("rest")
		what.remove_meta("squash")
		what.remove_meta("rest")
	return what.scale
