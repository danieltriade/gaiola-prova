## Pose de mira travada (DEC-013, item 16). As três alturas (mirar_baixo,
## mirar_parada, mirar_alto) são lidas uma vez, no quadro 0, sem a respiração.
## Durante a mira:
## - braços, antebraços, mãos e cano ficam exatamente na pose da altura escolhida
##   (no tiro, só o coice do clipe atirar é somado por cima);
## - tronco e pernas também; só a cabeça leva 25% da respiração de mirar_parada
##   (respirar no tronco balançaria as mãos, que estão presas nele);
## - trocar de altura é uma transição de 0,1 s e depois fica parado.
## A protagonista avança o AnimationPlayer à mão e chama apply() logo depois.
class_name AimBlend
extends RefCounted

const CLIPS := ["mirar_baixo", "mirar_parada", "mirar_alto"]
const ARM := ["braco.R", "antebraco.R", "mao.R", "braco.L", "antebraco.L", "mao.L", "boca_cano"]
const SWITCH_TIME := 0.1
const BREATH := 0.25
const BREATHING := ["cabeca"]  # o tronco carrega os braços: respirar nele mexeria as mãos

var level := 1  # 0 baixo, 1 meio, 2 alto
var weight := 0.0  # 0 = sem mira, 1 = mira inteira
var sk: Skeleton3D
var ap: AnimationPlayer
var ok_ := false
var bones: Array[int] = []
var is_arm: Array[bool] = []
var breathes: Array[bool] = []
var poses: Array = []  # por altura: {osso: [Quaternion, Vector3]}
var eff := {}  # pose travada atual (com a transição)
var from := {}
var shown := 1
var u := 1.0
var _saved := {}


func _init(skeleton: Skeleton3D, player: AnimationPlayer) -> void:
	sk = skeleton
	ap = player
	for c in CLIPS:
		if not ap.has_animation(c):
			return
	# todos os ossos: um osso fora dos clipes de mira (ex.: animado só no sacar)
	# também fica parado, senão leva as mãos junto
	for b in sk.get_bone_count():
		bones.append(b)
		is_arm.append(ARM.has(sk.get_bone_name(b)))
		breathes.append(BREATHING.has(sk.get_bone_name(b)))
	for c in CLIPS:
		poses.append(_sample(ap.get_animation(c), 0.0))
	eff = (poses[1] as Dictionary).duplicate()
	ok_ = true


func ok() -> bool:
	return ok_


## Pose de um clipe num instante: rotação e posição de cada osso (repouso quando não há trilha).
func _sample(an: Animation, t: float) -> Dictionary:
	var d := {}
	for b in bones:
		d[b] = _sample_bone(an, t, b)
	return d


## Antes de avançar a animação: devolve a pose sem a mira (ossos sem trilha
## na animação atual não acumulam de um quadro para o outro).
func restore() -> void:
	for b in _saved:
		sk.set_bone_pose_rotation(b, _saved[b][0])
		sk.set_bone_pose_position(b, _saved[b][1])
	_saved.clear()


## Diferença entre o clipe tocando agora e o quadro 0 dele (respiração, coice).
func _delta(b: int, an: Animation, t: float, base: Dictionary) -> Array:
	var cur: Array = _sample_bone(an, t, b)
	var q0: Quaternion = base[b][0]
	var p0: Vector3 = base[b][1]
	return [(q0.inverse() * (cur[0] as Quaternion)).normalized(), (cur[1] as Vector3) - p0]


var _cache := {}


func _base_of(an: Animation) -> Dictionary:
	if not _cache.has(an):
		_cache[an] = _sample(an, 0.0)
	return _cache[an]


func _sample_bone(an: Animation, t: float, b: int) -> Array:
	var q := sk.get_bone_rest(b).basis.get_rotation_quaternion()
	var p := sk.get_bone_rest(b).origin
	var name := sk.get_bone_name(b)
	for i in an.get_track_count():
		if an.track_get_path(i).get_concatenated_subnames() != name:
			continue
		if an.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			q = an.rotation_track_interpolate(i, t)
		elif an.track_get_type(i) == Animation.TYPE_POSITION_3D:
			p = an.position_track_interpolate(i, t)
	return [q, p]


func apply(delta: float) -> void:
	if not ok_:
		return
	# troca de altura: parte da pose em que estava e chega na nova em 0,1 s
	if level != shown:
		from = eff.duplicate()
		shown = level
		u = 0.0
	if u < 1.0:
		u = minf(u + delta / SWITCH_TIME, 1.0)
		var k := u * u * (3.0 - 2.0 * u)
		var to: Dictionary = poses[shown]
		for b in bones:
			eff[b] = [(from[b][0] as Quaternion).slerp(to[b][0], k), (from[b][1] as Vector3).lerp(to[b][1], k)]
	if weight < 0.001:
		return
	var cur_name := String(ap.current_animation)
	var an: Animation = ap.get_animation(cur_name) if cur_name != "" and ap.has_animation(cur_name) else null
	var t := ap.current_animation_position
	var breathe := cur_name == "mirar_parada"
	var recoil := cur_name == "atirar"
	for i in bones.size():
		var b := bones[i]
		var q: Quaternion = eff[b][0]
		var p: Vector3 = eff[b][1]
		if an and ((breathe and breathes[i]) or recoil):
			var d := _delta(b, an, t, _base_of(an))
			var s := BREATH if breathe else 1.0
			q = q * Quaternion.IDENTITY.slerp(d[0], s)
			p = p + (d[1] as Vector3) * s
		var cq := sk.get_bone_pose_rotation(b)
		var cp := sk.get_bone_pose_position(b)
		_saved[b] = [cq, cp]
		sk.set_bone_pose_rotation(b, cq.slerp(q, weight))
		sk.set_bone_pose_position(b, cp.lerp(p, weight))
