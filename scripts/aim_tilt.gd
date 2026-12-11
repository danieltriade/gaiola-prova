## Inclina tronco e braços da enfermeira para a altura da mira (pernas, corpo,
## cabeça) por cima da animação. A protagonista avança o AnimationPlayer à mão
## (modo manual) e chama apply() logo depois, em todo quadro.
class_name AimTilt
extends RefCounted

var pitch := 0.0  # radianos; positivo = mira para cima
var sk: Skeleton3D
var _bones: Array[int] = []
var _saved: Array[Quaternion] = []


func _init(skeleton: Skeleton3D) -> void:
	sk = skeleton
	for n in ["tronco", "braco.R", "braco.L"]:
		_bones.append(sk.find_bone(n))
		_saved.append(Quaternion())


## Antes de avançar a animação: devolve a pose sem inclinação (ossos sem trilha
## de animação não acumulam a inclinação de um quadro para o outro).
func restore() -> void:
	for i in _bones.size():
		if _bones[i] >= 0 and _saved[i] != Quaternion():
			sk.set_bone_pose_rotation(_bones[i], _saved[i])


func _rot_global(bone: int, q: Quaternion) -> void:
	var parent := sk.get_bone_parent(bone)
	var pq := sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion()
	sk.set_bone_pose_rotation(bone, (pq.inverse() * q * pq) * sk.get_bone_pose_rotation(bone))


func apply() -> void:
	for i in _bones.size():
		if _bones[i] >= 0:
			_saved[i] = sk.get_bone_pose_rotation(_bones[i])
	if absf(pitch) < 0.001:
		return
	# o modelo olha para +Z: girar em torno de X por -pitch levanta o que aponta para a frente
	if _bones[0] >= 0:
		_rot_global(_bones[0], Quaternion(Vector3.RIGHT, -pitch * 0.3))
	var arms := Quaternion(Vector3.RIGHT, -pitch * 0.7)
	for i in [1, 2]:
		if _bones[i] >= 0:
			_rot_global(_bones[i], arms)
