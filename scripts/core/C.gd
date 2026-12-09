class_name C
extends RefCounted
## Constantes e utilitários globais. OWNER: arquiteto (não renomear nada).

enum UClass { INFANTRY = 0, VEHICLE = 1, AIRCRAFT = 2, BUILDING = 3 }
enum Kind { UNIT = 0, BUILDING = 1, HUB = 2, TURRET = 3, NEUTRAL = 4 }

## owner_id de entidades neutras (pontos de captura, caixas, locais de expansão).
const NEUTRAL := -1
## Tamanho da célula da grade de navegação (metros).
const NAV_CELL := 2.0
## Tamanho da célula da névoa de guerra (metros).
const FOG_CELL := 4.0
## Equipe especial usada pelas hordas do modo Resistência.
const HORDE_TEAM := 99

const PLAYER_COLORS: Array[Color] = [
	Color(0.20, 0.70, 1.00), # Azul
	Color(1.00, 0.36, 0.16), # Laranja
	Color(0.32, 0.92, 0.42), # Verde
	Color(1.00, 0.84, 0.22), # Amarelo
	Color(0.78, 0.42, 1.00), # Roxo
	Color(1.00, 0.42, 0.68), # Rosa
	Color(0.92, 0.94, 0.96), # Branco
	Color(0.18, 0.90, 0.84), # Ciano
]
const COLOR_NAMES: Array[String] = ["Azul", "Laranja", "Verde", "Amarelo", "Roxo", "Rosa", "Branco", "Ciano"]

const DIFFICULTIES: Array[String] = ["facil", "normal", "dificil", "brutal"]
const DIFFICULTY_LABELS := {"facil": "Fácil", "normal": "Normal", "dificil": "Difícil", "brutal": "Brutal", "passivo": "Passivo"}


static func player_color(idx: int) -> Color:
	return PLAYER_COLORS[posmod(idx, PLAYER_COLORS.size())]


static func uclass_from_string(s: String) -> int:
	match s:
		"infantry":
			return UClass.INFANTRY
		"vehicle":
			return UClass.VEHICLE
		"aircraft":
			return UClass.AIRCRAFT
		"building", "turret":
			return UClass.BUILDING
	return UClass.INFANTRY


static func uclass_to_string(c: int) -> String:
	match c:
		UClass.INFANTRY:
			return "infantry"
		UClass.VEHICLE:
			return "vehicle"
		UClass.AIRCRAFT:
			return "aircraft"
	return "building"


## Rótulo em pt-BR da classe de armadura.
static func uclass_label(c: int) -> String:
	match c:
		UClass.INFANTRY:
			return "Infantaria"
		UClass.VEHICLE:
			return "Veículo"
		UClass.AIRCRAFT:
			return "Aeronave"
	return "Estrutura"


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func dist2d(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return sqrt(dx * dx + dz * dz)


static func dist2d_sq(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return dx * dx + dz * dz


static func v2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func v3(v: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(v.x, y, v.y)


## Yaw (rotation.y) que faz o eixo +Z do modelo apontar para `dir` (convenção MODEL_FRONT = +Z).
static func yaw_to(dir: Vector3) -> float:
	return atan2(dir.x, dir.z)


## "150 S · 50 E" — formato curto de custo para a UI.
static func fmt_cost(cost: Dictionary) -> String:
	var sup := int(cost.get("sup", 0))
	var ene := int(cost.get("ene", 0))
	if ene <= 0:
		return "%d S" % sup
	if sup <= 0:
		return "%d E" % ene
	return "%d S · %d E" % [sup, ene]


static func fmt_time(seconds: float) -> String:
	var s := int(maxf(seconds, 0.0))
	return "%02d:%02d" % [s / 60, s % 60]
