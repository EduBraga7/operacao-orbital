extends Node
## Animador leve por convenção de nome (anexado por Models a raízes que tenham nós Spin_* / Bob_*).
##  - "Spin_*": gira em torno do eixo Y local. Sufixos no nome: "Fast" (x3), "Slow" (x0,35), "Rev" (sentido inverso).
##  - "Bob_*": flutua para cima/baixo. Sufixo "Big" = amplitude dupla.
## Sem trabalho quando nada é encontrado ou quando o modelo está oculto. OWNER: models-lib.

var _spins: Array[Node3D] = []
var _spin_speed: Array[float] = []
var _bobs: Array[Node3D] = []
var _bob_base: Array[float] = []
var _bob_amp: Array[float] = []
var _bob_phase: Array[float] = []
var _t: float = 0.0
var _root: Node3D = null


## Procura nós Spin_*/Bob_* sob `root`. Retorna true se encontrou algum.
func setup(root: Node3D) -> bool:
	_root = root
	_scan(root)
	var any: bool = not _spins.is_empty() or not _bobs.is_empty()
	set_process(any)
	return any


func _scan(n: Node) -> void:
	for c in n.get_children():
		if c is Node3D:
			var nm: String = String(c.name)
			if nm.begins_with("Spin_"):
				var sp: float = 1.1
				if nm.contains("Fast"):
					sp *= 3.0
				if nm.contains("Slow"):
					sp *= 0.35
				if nm.contains("Rev"):
					sp = -sp
				_spins.append(c as Node3D)
				_spin_speed.append(sp)
			elif nm.begins_with("Bob_"):
				var nd := c as Node3D
				_bobs.append(nd)
				_bob_base.append(nd.position.y)
				_bob_amp.append(0.3 if nm.contains("Big") else 0.15)
				_bob_phase.append(float(nm.hash() % 628) * 0.01)
		_scan(c)


func _process(delta: float) -> void:
	if _root == null or not is_instance_valid(_root) or not _root.is_visible_in_tree():
		return
	_t += delta
	for i in _spins.size():
		var n: Node3D = _spins[i]
		if is_instance_valid(n):
			n.rotate_object_local(Vector3.UP, _spin_speed[i] * delta)
	for i in _bobs.size():
		var b: Node3D = _bobs[i]
		if is_instance_valid(b):
			b.position.y = _bob_base[i] + sin(_t * 1.9 + _bob_phase[i]) * _bob_amp[i]
