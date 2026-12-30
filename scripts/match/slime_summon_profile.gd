class_name SlimeSummonProfile
extends Resource

## 史莱姆召唤物的共享定义：史莱姆弹跳与史莱姆弹射在技能表中引用同一个实例，
## 因此生命、衰减、踢球间隔、包裹时长与出球速度始终相同；生成召唤物时复制一份作为快照。

## 技能试验场“数值”页的参数中文显示名；与 @export 变量一一对应，只影响界面显示。
const PARAM_LABELS := {
	"max_health": "生命上限",
	"health_decay_per_second": "每秒生命衰减",
	"kick_cooldown": "踢球间隔",
	"hold_duration": "包裹时长",
	"shot_speed": "射门球速",
	"pass_speed": "传球球速",
	"clear_speed": "解围球速",
}

## 召唤物生命上限。
@export var max_health: float = 50.0
## 召唤物每秒自然失去的生命值。
@export var health_decay_per_second: float = 25.0
## 召唤物两次踢球之间的最短间隔，单位：秒。
@export var kick_cooldown: float = 0.45
## 召唤物把球包裹住后，经过多少秒才踢出；期间球不能被攻击。
@export var hold_duration: float = 0.2
## 召唤物射门时赋予球的初速度，单位：像素/秒。
@export var shot_speed: float = 380.0
## 召唤物传球时赋予球的初速度，单位：像素/秒。
@export var pass_speed: float = 290.0
## 召唤物既无射门角度也无传球线路时，向安全空当解围的球速，单位：像素/秒。
@export var clear_speed: float = 250.0


## 复制当前的生成参数，避免已生成的投射物或召唤物随后受到技能调参影响。
func snapshot() -> SlimeSummonProfile:
	var copy := SlimeSummonProfile.new()
	copy.max_health = max_health
	copy.health_decay_per_second = health_decay_per_second
	copy.kick_cooldown = kick_cooldown
	copy.hold_duration = hold_duration
	copy.shot_speed = shot_speed
	copy.pass_speed = pass_speed
	copy.clear_speed = clear_speed
	return copy
