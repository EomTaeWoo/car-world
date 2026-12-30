shader_type canvas_item;
// 땅과 나무에 계절 옷을 입힌다. 봄과 여름에는 쓰지 않는다(scripts/scenery.gd의 dress).
#include "res://scripts/season.gdshaderinc"
uniform int season = 0;
uniform float light = 0.62;
uniform float road = 0.0;
uniform float leaf = 1.0;

void fragment() {
	COLOR.rgb = season_dress(COLOR.rgb, season, light, road, leaf);
}
