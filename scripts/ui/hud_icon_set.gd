class_name HudIconSet
extends RefCounted
## Ícones do HUD em PNG branco (Tabler Icons, licença MIT — assets/icons/hud/LICENSE_tabler.txt).
## Gerados por tools/icons/bake_hud_icons.gd. Sem arquivo para o tipo → null (HudIcon cai no desenho vetorial antigo).

const DIR := "res://assets/icons/hud/"
const ALIAS := {"barracks": "infantry", "garage": "vehicle", "hangar": "aircraft"}

static var _cache: Dictionary = {}


static func get_tex(kind: String) -> Texture2D:
	var k: String = ALIAS.get(kind, kind)
	if _cache.has(k):
		return _cache[k]
	var path := DIR + k + ".png"
	var t: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_cache[k] = t
	return t
