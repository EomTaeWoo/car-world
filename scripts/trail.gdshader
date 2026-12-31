shader_type canvas_item;
// 빨리 달릴 때 뒤에 남는 잔상: 자동차 그림을 차체 색으로 물들여 옅게 그린다. 얼굴은 그리지 않아서 가볍다
uniform vec4 paint : source_color = vec4(1.0);

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, paint.rgb, 0.6);
}
