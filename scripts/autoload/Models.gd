extends Node
## Autoload "Models": biblioteca de visuais. Carrega GLBs de res://assets/models/<facção>/<model_id>.glb
## (gerados no Blender por tools/blender/*.py) e, se ausentes/falharem, gera FALLBACKS procedurais estilizados
## (primitivas com chanfros simulados, materiais PBR, emissivos) — o jogo deve ficar bonito mesmo sem GLB.
## OWNER: agente models-lib.
##
## Convenções dos GLB (ver docs/ARCHITECTURE.md §Arte):
##  - Frente do modelo = +Z no Godot (= -Y no Blender). Origem no chão (base do modelo), escala em metros.
##  - Materiais cujo nome começa com "Team" recebem a cor do jogador: "TeamPaint" (albedo) e
##    "TeamGlow" (emissão). Os demais materiais mantêm a paleta da facção.
##  - Nós "T2_*" / "T3_*": visíveis apenas no tier/nível >= 2 / 3 (set_visual_tier).
##  - Veículos podem ter nó "Turret" (gira para o alvo); torretas têm nó "Head".
##  - Infantaria: o GLB é UM soldado; o esquadrão é montado aqui (def.squad_size cópias em formação).
##  - Nós "Spin_*" giram continuamente no eixo vertical local; "Bob_*" flutuam (animação aplicada aqui).
##  - Aeronaves: origem no CENTRO do corpo (a Unit posiciona em fly_height). Demais: origem no chão.
##  - Visuais de captura/caixa/expansão usam "TeamGlow" onde a cor do dono deve aparecer (CapturePoint chama
##    apply_team_color(root, cor_do_dono) ao trocar de dono; neutro = cinza claro).
## Cache de PackedScene por caminho; materiais de time cacheados por (material, cor).
##
## Extras (além do contrato): `use_glb` (false força fallbacks — testes), `animate` (false = sem animador),
## `model_source(root)` ("glb" | "fallback"), `has_glb(rel_path)`, `attach_animator(root)`, `is_building_model(root)`.

const Kit = preload("res://scripts/visual/ModelKit.gd")
const FUnits = preload("res://scripts/visual/FallbackUnits.gd")
const FBuildings = preload("res://scripts/visual/FallbackBuildings.gd")
const FProps = preload("res://scripts/visual/FallbackProps.gd")
const AnimatorScript = preload("res://scripts/visual/ModelAnimator.gd")

const MODEL_DIR := "res://assets/models/"
const NEUTRAL_COLOR := Color(0.78, 0.80, 0.84)
const FLASH_ALPHA := 0.55

## false => ignora GLBs (usa só fallbacks procedurais). Útil em testes.
var use_glb: bool = true
## false => não anexa ModelAnimator (padrão: desligado em headless).
var animate: bool = true

var _scenes: Dictionary = {}
var _templates: Dictionary = {}
var _holder: Node3D = null
var _team_mats: Dictionary = {}
var _biome_mats: Dictionary = {}
var _cons_mat: ShaderMaterial = null
var _flashes: Dictionary = {}


func _ready() -> void:
	animate = DisplayServer.get_name() != "headless"
	set_process(false)


# =========================================================================== criação de visuais

## Raiz Node3D. Esquadrões: filhos "Member0".."MemberN-1" e root.set_meta("members", Array[Node3D]).
func create_unit_visual(faction_id: String, unit_def: Dictionary, color: Color) -> Node3D:
	var model_id: String = str(unit_def.get("model", unit_def.get("id", "")))
	var cls: String = str(unit_def.get("class", "infantry"))
	var squad: int = int(unit_def.get("squad_size", 1))
	var mscale: float = float(unit_def.get("model_scale", 1.0))
	var root: Node3D
	if cls == "infantry" or squad > 1:
		root = Node3D.new()
		root.name = model_id
		var members: Array[Node3D] = []
		var offs: Array[Vector2] = _squad_offsets(maxi(squad, 1), float(unit_def.get("radius", 1.6)))
		for i in offs.size():
			var m: Node3D = _unit_single(faction_id, model_id, unit_def)
			m.name = "Member%d" % i
			m.position = Vector3(offs[i].x, 0.0, offs[i].y)
			m.scale = Vector3.ONE * mscale
			# leve variação de giro para parecer natural, mas todos olham para a frente
			root.add_child(m)
			members.append(m)
		root.set_meta("members", members)
		root.set_meta("model_src", str(members[0].get_meta("model_src", "fallback")) if not members.is_empty() else "fallback")
	else:
		root = _unit_single(faction_id, model_id, unit_def)
		root.scale = Vector3.ONE * mscale
	return _finish(root, color, 1)


func create_building_visual(faction_id: String, building_id: String, building_def: Dictionary, color: Color) -> Node3D:
	var model_id: String = str(building_def.get("model", "%s_%s" % [faction_id, building_id]))
	var root: Node3D = _model(faction_id, model_id, "b", func() -> Node3D: return FBuildings.build_building(faction_id, building_id, building_def))
	return _finish(root, color, 1)


func create_hub_visual(faction_id: String, hub_def: Dictionary, color: Color, is_main: bool) -> Node3D:
	var model_id: String = str(hub_def.get("model", "%s_hub" % faction_id))
	var root: Node3D = _model(faction_id, model_id, "h", func() -> Node3D: return FBuildings.build_hub(faction_id))
	if not is_main:
		root.scale = Vector3.ONE * 0.8
	return _finish(root, color, 1)


## Possui filho "Head" (pivô de yaw).
func create_turret_visual(faction_id: String, turret_def: Dictionary, color: Color) -> Node3D:
	var model_id: String = str(turret_def.get("model", "%s_turret" % faction_id))
	var root: Node3D = _model(faction_id, model_id, "t", func() -> Node3D: return FBuildings.build_turret(faction_id))
	return _finish(root, color, 1)


## Plataforma de slot de construção (estilo da facção).
func create_slot_pad_visual(faction_id: String) -> Node3D:
	var root: Node3D = _model(faction_id, "%s_pad" % faction_id, "p", func() -> Node3D: return FBuildings.build_pad(faction_id))
	return _finish(root, faction_color(faction_id), 1)


## point_type: "supply" | "energy" | "control"
func create_capture_visual(point_type: String) -> Node3D:
	var pt: String = point_type if point_type in ["supply", "energy", "control"] else "supply"
	var root: Node3D = _model("props", "capture_%s" % pt, "c", func() -> Node3D: return FProps.build_capture(pt))
	return _finish(root, NEUTRAL_COLOR, 1)


func create_crate_visual() -> Node3D:
	var root: Node3D = _model("props", "supply_crate", "k", func() -> Node3D: return FProps.build_crate())
	return _finish(root, Color(1.0, 0.8, 0.25), 1)


func create_expansion_pad_visual() -> Node3D:
	var root: Node3D = _model("props", "expansion_pad", "e", func() -> Node3D: return FProps.build_expansion_pad())
	return _finish(root, NEUTRAL_COLOR, 1)


## kind: "rock_small" | "rock_large" | "cliff" | "crystal" | "wreck" | "plant" | "spire" | "debris"
## biome: "desert" | "ice" | "volcanic" | "jungle" | "lunar" (ajusta cores).
## O Node3D retornado é um invólucro neutro (o chamador pode posicionar/girar/escalar); o visual é filho,
## com giro/escala aleatórios determinísticos pela seed (penhasco: sem giro aleatório).
func create_prop(kind: String, p_seed: int, biome: String) -> Node3D:
	var wrapper := Node3D.new()
	wrapper.name = "Prop_%s" % kind
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed * 2654435761 + 97
	var variant: String = "a" if rng.randi() % 2 == 0 else "b"
	var model_id: String = _prop_model_id(kind, variant)
	var visual: Node3D = _model("props", model_id, "r", func() -> Node3D: return FProps.build_prop(model_id))
	var is_cliff: bool = kind == "cliff"
	if not is_cliff:
		visual.rotation.y = rng.randf() * TAU
	var s: float = rng.randf_range(0.88, 1.18)
	if is_cliff:
		visual.scale = Vector3(1.0, rng.randf_range(0.9, 1.15), 1.0)
	elif kind == "plant" or kind == "crystal":
		visual.scale = Vector3(s, s * rng.randf_range(0.9, 1.25), s)
	else:
		visual.scale = Vector3(s, s * rng.randf_range(0.85, 1.2), s)
	wrapper.add_child(visual)
	_apply_biome(visual, biome, absi(p_seed) % 3)
	return wrapper


# =========================================================================== operações sobre visuais

## Aplica a cor do jogador aos materiais "Team*" (duplicando e cacheando materiais).
func apply_team_color(root: Node3D, color: Color) -> void:
	if root == null or not is_instance_valid(root):
		return
	root.set_meta("team_color", color)
	var meshes: Array[MeshInstance3D] = _meshes(root)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var meta_key: String = "_ts%d" % s
			var src: Material = null
			if mi.has_meta(meta_key):
				src = mi.get_meta(meta_key)
			else:
				src = mi.get_surface_override_material(s)
				if src == null:
					src = mi.mesh.surface_get_material(s)
				if src == null or not String(src.resource_name).begins_with("Team"):
					continue
				mi.set_meta(meta_key, src)
			mi.set_surface_override_material(s, _team_material(src, color))
	if root.has_meta("_cons"):
		_update_construction(root, float(root.get_meta("_cons_p", 0.0)), meshes)


## Mostra/esconde nós T2_*/T3_*.
func set_visual_tier(root: Node3D, tier: int) -> void:
	if root == null or not is_instance_valid(root):
		return
	_tier_walk(root, tier)
	root.set_meta("visual_tier", tier)


## Aparência de construção (0..1): holograma/andaime translúcido que cresce de baixo para cima e se
## solidifica; 1 = aparência normal (materiais originais restaurados).
func set_construction_look(root: Node3D, progress: float) -> void:
	if root == null or not is_instance_valid(root):
		return
	var p: float = clampf(progress, 0.0, 1.0)
	var meshes: Array[MeshInstance3D] = _meshes(root)
	if p >= 0.999:
		if root.has_meta("_cons"):
			for mi in meshes:
				mi.material_override = null
			root.remove_meta("_cons")
			root.remove_meta("_cons_p")
		return
	if not root.has_meta("_cons"):
		root.set_meta("_cons", true)
		var mat: ShaderMaterial = _construction_material()
		for mi in meshes:
			mi.material_override = mat
			mi.set_instance_shader_parameter("base_color", _base_albedo(mi))
	_update_construction(root, p, meshes)


## Pisca/realça (ex.: ao receber dano) — opcional, barato.
func flash(root: Node3D, color: Color = Color(1, 1, 1), duration: float = 0.08) -> void:
	if root == null or not is_instance_valid(root):
		return
	var id: int = root.get_instance_id()
	var entry: Dictionary
	if _flashes.has(id):
		entry = _flashes[id]
	else:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.no_depth_test = false
		var meshes: Array[MeshInstance3D] = _meshes(root)
		for mi in meshes:
			mi.material_overlay = m
		entry = {"root": root, "mat": m, "meshes": meshes}
		_flashes[id] = entry
	var dur: float = maxf(duration, 0.02)
	entry["t"] = dur
	entry["dur"] = dur
	entry["color"] = color
	var mat: StandardMaterial3D = entry["mat"]
	mat.albedo_color = Color(color.r, color.g, color.b, FLASH_ALPHA)
	set_process(true)


## Anexa o ModelAnimator se a raiz tiver nós Spin_*/Bob_* (idempotente). Retorna true se anexou/existe.
func attach_animator(root: Node3D, force: bool = false) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	if root.has_node("ModelAnimator"):
		return true
	if not animate and not force:
		return false
	var an: Node = AnimatorScript.new()
	an.name = "ModelAnimator"
	root.add_child(an)
	if an.call("setup", root):
		return true
	root.remove_child(an)
	an.free()
	return false


func model_source(root: Node) -> String:
	if root == null:
		return ""
	return str(root.get_meta("model_src", ""))


func has_glb(rel_path: String) -> bool:
	return _glb_scene(rel_path) != null


## Cor "oficial" da facção (UI/neutros). Usa a paleta do kit (independe de GameDB).
func faction_color(faction_id: String) -> Color:
	if GameDB != null and GameDB.has_method("get_faction"):
		var f: Dictionary = GameDB.get_faction(faction_id)
		var cols: Dictionary = f.get("colors", {})
		var c: Variant = cols.get("primary", null)
		if c is Color:
			return c
	return Kit.faction_main_color(faction_id)


func _process(delta: float) -> void:
	var done: Array[int] = []
	for id in _flashes:
		var e: Dictionary = _flashes[id]
		var root: Node3D = e["root"] if is_instance_valid(e["root"]) else null
		var t: float = float(e["t"]) - delta
		e["t"] = t
		if root == null or t <= 0.0:
			if root != null:
				for mi in (e["meshes"] as Array):
					if is_instance_valid(mi):
						(mi as MeshInstance3D).material_overlay = null
			done.append(id)
			continue
		var c: Color = e["color"]
		var k: float = t / float(e["dur"])
		(e["mat"] as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b, FLASH_ALPHA * k)
	for id in done:
		_flashes.erase(id)
	if _flashes.is_empty():
		set_process(false)


# =========================================================================== internos: carga

func _finish(root: Node3D, color: Color, tier: int) -> Node3D:
	apply_team_color(root, color)
	set_visual_tier(root, tier)
	attach_animator(root)
	return root


## Instancia GLB (se existir) ou fallback. `dir` = pasta da facção/"props"; `kind` identifica o tipo (chave do cache).
func _model(dir: String, model_id: String, kind: String, builder: Callable) -> Node3D:
	var n: Node3D = null
	if use_glb:
		n = _instance_glb("%s/%s.glb" % [dir, model_id])
	if n != null:
		n.set_meta("model_src", "glb")
		return n
	n = _fallback_instance("%s:%s:%s" % [kind, dir, model_id], builder)
	n.set_meta("model_src", "fallback")
	return n


func _unit_single(faction_id: String, model_id: String, unit_def: Dictionary) -> Node3D:
	var cls: String = str(unit_def.get("class", "infantry"))
	return _model(faction_id, model_id, "u" + cls, func() -> Node3D: return FUnits.build(faction_id, model_id, unit_def))


func _glb_scene(rel_path: String) -> PackedScene:
	if _scenes.has(rel_path):
		return _scenes[rel_path]
	var path: String = MODEL_DIR + rel_path
	var ps: PackedScene = null
	if ResourceLoader.exists(path):
		var r: Resource = ResourceLoader.load(path)
		if r is PackedScene:
			ps = r
	_scenes[rel_path] = ps
	return ps


func _instance_glb(rel_path: String) -> Node3D:
	var ps: PackedScene = _glb_scene(rel_path)
	if ps == null:
		return null
	var inst: Node = ps.instantiate()
	if inst is Node3D:
		return inst as Node3D
	if inst != null:
		inst.free()
	return null


func _fallback_instance(key: String, builder: Callable) -> Node3D:
	var tpl: Node3D = null
	if _templates.has(key):
		tpl = _templates[key]
	else:
		tpl = builder.call() as Node3D
		if tpl == null:
			tpl = Node3D.new()
		_get_holder().add_child(tpl)
		_templates[key] = tpl
	var inst: Node3D = tpl.duplicate() as Node3D
	inst.name = tpl.name
	return inst


func _get_holder() -> Node3D:
	if _holder == null:
		_holder = Node3D.new()
		_holder.name = "FallbackTemplates"
		_holder.visible = false
		add_child(_holder)
	return _holder


func _prop_model_id(kind: String, variant: String) -> String:
	match kind:
		"rock_small", "rock_large", "crystal", "wreck", "plant":
			return "%s_%s" % [kind, variant]
		"cliff":
			return "cliff_a"
		"spire":
			return "spire_a"
		"debris":
			return "debris_a"
	return "rock_small_%s" % variant


## Posições (x, z) tidy de esquadrão: fileiras alternadas, tamanho ligado ao raio da unidade.
func _squad_offsets(n: int, radius: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if n <= 1:
		out.append(Vector2.ZERO)
		return out
	var rows: int = 1 if n <= 2 else 2
	var sp: float = clampf(radius * 0.8, 0.9, 1.5)
	var per_row: Array[int] = []
	var rem: int = n
	for r in rows:
		var cnt: int = int(ceil(float(rem) / float(rows - r)))
		per_row.append(cnt)
		rem -= cnt
	for r in rows:
		var cnt2: int = per_row[r]
		var z: float = (float(r) - float(rows - 1) * 0.5) * sp * 0.95
		for i in cnt2:
			var x: float = (float(i) - float(cnt2 - 1) * 0.5) * sp
			if r % 2 == 1:
				x += sp * 0.25
			out.append(Vector2(x, z))
	return out


# =========================================================================== internos: cores/tier/construção

func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	_collect_meshes(root, out)
	return out


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


func _team_material(src: Material, color: Color) -> Material:
	var key: String = "%d|%s" % [src.get_instance_id(), color.to_html(false)]
	if _team_mats.has(key):
		return _team_mats[key]
	var m: Material = src.duplicate()
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		if String(src.resource_name).begins_with("TeamGlow"):
			bm.albedo_color = Color(color.r * 0.45, color.g * 0.45, color.b * 0.45, 1.0)
			bm.emission_enabled = true
			bm.emission = color
			bm.emission_energy_multiplier = 2.6
		else:
			bm.albedo_color = color
	_team_mats[key] = m
	return m


func _tier_walk(n: Node, tier: int) -> void:
	for c in n.get_children():
		if c is Node3D:
			var nm: String = String(c.name)
			if nm.begins_with("T2_"):
				(c as Node3D).visible = tier >= 2
			elif nm.begins_with("T3_"):
				(c as Node3D).visible = tier >= 3
		_tier_walk(c, tier)


func _construction_material() -> ShaderMaterial:
	if _cons_mat == null:
		_cons_mat = ShaderMaterial.new()
		_cons_mat.shader = load("res://scripts/visual/construction.gdshader") as Shader
		_cons_mat.resource_name = "ConstructionLook"
	return _cons_mat


func _base_albedo(mi: MeshInstance3D) -> Color:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return Color(0.6, 0.6, 0.6)
	var m: Material = mi.get_surface_override_material(0)
	if m == null:
		m = mi.mesh.surface_get_material(0)
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).albedo_color
	return Color(0.6, 0.6, 0.6)


func _update_construction(root: Node3D, p: float, meshes: Array[MeshInstance3D]) -> void:
	root.set_meta("_cons_p", p)
	var yr: Vector2 = _local_y_range(root, meshes)
	var sy: float = 1.0
	var oy: float = 0.0
	if root.is_inside_tree():
		sy = root.global_transform.basis.get_scale().y
		oy = root.global_position.y
	else:
		sy = root.scale.y
		oy = root.position.y
	var y0: float = oy + yr.x * sy
	var y1: float = oy + yr.y * sy
	var tc: Color = root.get_meta("team_color", Color(0.3, 0.8, 1.0))
	for mi in meshes:
		mi.set_instance_shader_parameter("progress", p)
		mi.set_instance_shader_parameter("y_min", y0)
		mi.set_instance_shader_parameter("y_max", y1)
		mi.set_instance_shader_parameter("team_color", tc)


## Faixa vertical (y mín/máx) dos meshes visíveis no espaço local da raiz (cacheada na raiz).
func _local_y_range(root: Node3D, meshes: Array[MeshInstance3D]) -> Vector2:
	if root.has_meta("_yr"):
		return root.get_meta("_yr")
	var lo: float = INF
	var hi: float = -INF
	for mi in meshes:
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		var hidden: bool = false
		while n != null and n != root:
			if n is Node3D:
				var n3 := n as Node3D
				xf = n3.transform * xf
				if not n3.visible:
					hidden = true
			n = n.get_parent()
		if hidden:
			continue
		var bb: AABB = xf * mi.get_aabb()
		lo = minf(lo, bb.position.y)
		hi = maxf(hi, bb.end.y)
	if lo > hi:
		lo = 0.0
		hi = 4.0
	var r := Vector2(lo, hi)
	root.set_meta("_yr", r)
	return r


# =========================================================================== internos: biomas

const BIOMES := {
	"desert": {
		"Rock": Color(0.56, 0.34, 0.24), "RockTop": Color(0.74, 0.52, 0.34), "RockVein": Color(0.42, 0.24, 0.18),
		"vein_e": 0.0, "vein_c": Color(0, 0, 0),
		"Crystal": Color(1.0, 0.62, 0.22), "crystal_e": Color(1.0, 0.55, 0.15), "Plant": Color(0.46, 0.50, 0.22),
		"PlantGlow": Color(1.0, 0.7, 0.25), "Ground": Color(0.66, 0.46, 0.30),
	},
	"ice": {
		"Rock": Color(0.62, 0.72, 0.80), "RockTop": Color(0.94, 0.97, 1.0), "RockVein": Color(0.55, 0.85, 1.0),
		"vein_e": 0.6, "vein_c": Color(0.4, 0.8, 1.0),
		"Crystal": Color(0.55, 0.92, 1.0), "crystal_e": Color(0.4, 0.85, 1.0), "Plant": Color(0.62, 0.82, 0.88),
		"PlantGlow": Color(0.6, 0.95, 1.0), "Ground": Color(0.85, 0.92, 0.98),
	},
	"volcanic": {
		"Rock": Color(0.13, 0.12, 0.13), "RockTop": Color(0.08, 0.075, 0.085), "RockVein": Color(1.0, 0.38, 0.08),
		"vein_e": 2.6, "vein_c": Color(1.0, 0.36, 0.06),
		"Crystal": Color(1.0, 0.28, 0.12), "crystal_e": Color(1.0, 0.3, 0.08), "Plant": Color(0.30, 0.10, 0.08),
		"PlantGlow": Color(1.0, 0.45, 0.1), "Ground": Color(0.12, 0.11, 0.12),
	},
	"jungle": {
		"Rock": Color(0.30, 0.34, 0.36), "RockTop": Color(0.18, 0.46, 0.38), "RockVein": Color(0.35, 0.9, 0.8),
		"vein_e": 0.9, "vein_c": Color(0.3, 0.95, 0.8),
		"Crystal": Color(0.75, 0.3, 1.0), "crystal_e": Color(0.65, 0.25, 1.0), "Plant": Color(0.10, 0.55, 0.50),
		"PlantGlow": Color(0.85, 0.35, 1.0), "Ground": Color(0.15, 0.30, 0.25),
	},
	"lunar": {
		"Rock": Color(0.50, 0.50, 0.52), "RockTop": Color(0.68, 0.68, 0.70), "RockVein": Color(0.34, 0.34, 0.37),
		"vein_e": 0.0, "vein_c": Color(0, 0, 0),
		"Crystal": Color(0.6, 0.78, 1.0), "crystal_e": Color(0.5, 0.7, 1.0), "Plant": Color(0.55, 0.58, 0.55),
		"PlantGlow": Color(0.7, 0.85, 1.0), "Ground": Color(0.55, 0.55, 0.57),
	},
}


func _apply_biome(root: Node3D, biome: String, variant: int) -> void:
	var tint: Dictionary = BIOMES.get(biome, BIOMES["desert"])
	for mi in _meshes(root):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			if src == null:
				continue
			var base: String = String(src.resource_name).get_slice(".", 0)
			if not tint.has(base):
				continue
			mi.set_surface_override_material(s, _biome_material(src, base, biome, tint, variant))


func _biome_material(src: Material, base: String, biome: String, tint: Dictionary, variant: int) -> Material:
	var key: String = "%d|%s|%d" % [src.get_instance_id(), biome, variant]
	if _biome_mats.has(key):
		return _biome_mats[key]
	var m: Material = src.duplicate()
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		var c: Color = tint[base]
		var k: float = 1.0 + (float(variant) - 1.0) * 0.07
		bm.albedo_color = Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), 1.0)
		if base == "RockVein":
			var e: float = tint["vein_e"]
			bm.emission_enabled = e > 0.0
			if e > 0.0:
				bm.emission = tint["vein_c"]
				bm.emission_energy_multiplier = e
		elif base == "Crystal":
			bm.emission_enabled = true
			bm.emission = tint["crystal_e"]
			bm.emission_energy_multiplier = 1.4
		elif base == "PlantGlow":
			bm.emission_enabled = true
			bm.emission = c
			bm.emission_energy_multiplier = 2.2
	_biome_mats[key] = m
	return m
