extends Node2D
## 앞뒤가 있는 무대. 자식을 발밑(position.y)이 위쪽인 것부터 차례로 세워, 앞에 있는 것이 뒤에 있는 것을 가린다.
## 엔진의 y_sort는 그리는 순서만 바꾸고 누르는 순서는 그대로라서, 자식의 순서를 직접 맞춘다.
## 그래서 겹쳐 있어도 앞에 보이는 것이 눌린다. 순서가 바뀔 때만 옮긴다.


func _process(_delta: float) -> void:
	arrange()


func arrange() -> void:
	for i in range(1, get_child_count()):
		var one := get_child(i) as Node2D
		var to := i
		while to > 0 and _depth(get_child(to - 1)) > _depth(one):
			to -= 1
		if to != i:
			move_child(one, to)


## 발밑의 높이. 뛰어오르거나 날아가는 것은 depth 메타로 땅의 자리를 알려 준다
static func _depth(one: Node) -> float:
	return one.get_meta("depth", (one as Node2D).position.y)
