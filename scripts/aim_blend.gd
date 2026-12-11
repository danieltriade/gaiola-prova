## Mistura da mira por peso (nota do Diretor de Arte, seção 7): mirar_baixo,
## mirar_parada e mirar_alto têm 30 quadros, mesma fase e mesmos ossos.
## A diferença (baixo ou alto) - parada é somada por cima da animação que
## estiver tocando (mirar_parada, atirar), então o coice do tiro continua.
## A protagonista avança o AnimationPlayer à mão e chama apply() logo depois.
class_name AimBlend
extends RefCounted

const CLIPS := ["mirar_baixo", "mirar_parada", "mirar_alto"]

var amount := 0.0  # -1 = baixo, 0 = corpo, +1 = alto
var weight := 0.0  # 0 = sem mira, 1 = mira inteira
var sk: Skeleton3D
var clips: Array[Animation] = []
var tracks: Array = []  # [osso, tipo, [índice da trilha em cada clipe ou -1]]
var _saved := {}


func _init(skeleton: Skeleton3D, ap: AnimationPlayer) -> void:
	sk = skeleton
	for c in CLIPS:
		clips.append(ap.get_animation(c) if ap.has_animation(c) else null)
	if clips.has(null):
		clips.clear()
		return
	var seen := {}
	for an in clips:
		for i in an.get_track_count():
			var ty := an.track_get_type(i)
			if ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_POSITION_3D:
				continue
			var path := an.track_get_path(i)
			var key := "%s|%d" % [path, ty]
			if seen.has(key):
				continue
			seen[key] = true
			var bone := sk.find_bone(path.get_concatenated_subnames())
			if bone < 0:
				continue
			var idx := []
			for an2 in clips:
				idx.append(an2.find_track(path, ty))
			tracks.append([bone, ty, idx])


func ok() -> bool:
	return not clips.is_empty()


## Antes de avançar a animação: devolve a pose sem a mistura (ossos sem trilha
## na animação atual não acumulam de um quadro para o outro).
func restore() -> void:
	for k in _saved:
		var b: int = k >> 1
		if k & 1:
			sk.set_bone_pose_position(b, _saved[k])
		else:
			sk.set_bone_pose_rotation(b, _saved[k])
	_saved.clear()


func _rot(c: int, i: int, bone: int, t: float) -> Quaternion:
	return clips[c].rotation_track_interpolate(i, t) if i >= 0 else sk.get_bone_rest(bone).basis.get_rotation_quaternion()


func _pos(c: int, i: int, bone: int, t: float) -> Vector3:
	return clips[c].position_track_interpolate(i, t) if i >= 0 else sk.get_bone_rest(bone).origin


func apply(t: float) -> void:
	if not ok() or weight < 0.001 or absf(amount) < 0.001:
		return
	var side := 0 if amount < 0.0 else 2
	var w := absf(amount)
	t = fmod(t, clips[1].length)
	for tr in tracks:
		var bone: int = tr[0]
		var idx: Array = tr[2]
		if tr[1] == Animation.TYPE_ROTATION_3D:
			var qm := _rot(1, idx[1], bone, t)
			var qs := _rot(side, idx[side], bone, t)
			var delta := (qm.inverse() * qm.slerp(qs, w)).normalized()
			var cur := sk.get_bone_pose_rotation(bone)
			_saved[bone << 1] = cur
			sk.set_bone_pose_rotation(bone, cur * Quaternion.IDENTITY.slerp(delta, weight))
		else:
			var pm := _pos(1, idx[1], bone, t)
			var ps := _pos(side, idx[side], bone, t)
			var cur := sk.get_bone_pose_position(bone)
			_saved[(bone << 1) | 1] = cur
			sk.set_bone_pose_position(bone, cur + (ps - pm) * w * weight)
