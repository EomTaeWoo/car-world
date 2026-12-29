extends "res://scripts/snack_shop.gd"
## 간식 도감: 먹어 본 간식은 그림과 이름이, 아직 못 먹은 간식은 그림자가 보인다. 사는 버튼은 없다.


func _start() -> void:
	for i in Snacks.SNACKS.size():
		var entry := Snacks.SNACKS[i]
		var got := GameState.snacks.has(entry.id)
		var card := ShopCard.new(Snacks.picture(entry.id), spot(i, 4, CARD, 16.0), CARD)
		card.caption = entry.name if got else "?"
		card.fill = Color("fff6dc") if got else Color("d9d5ea")
		card.shadow = not got
		card.pressed.connect(choose.bind(entry.id))
		add_child(card)
		cards[entry.id] = card
	cards.values()[0].grab_focus()
	if GameState.snacks.size() == Snacks.SNACKS.size():
		say(preload("res://assets/sprites/star.svg"), "도감을 다 모았어요!")
		Sound.play("success")
		Burst.fire(self, STAND - Vector2(0, 260), 40)
		car.cheer()
	else:
		say(ALBUM, "%d개 중에 %d개 모았어요!" % [Snacks.SNACKS.size(), GameState.snacks.size()])


func choose(id: String) -> void:
	if GameState.snacks.has(id):
		say(Snacks.picture(id), "%s, %d번 먹었어요!" % [Snacks.find(id).name, GameState.snacks[id]])
		car.cheer()
	else:
		cards[id].shake()
		say(Snacks.picture("popcorn"), "간식 가게에서 만나요!")
