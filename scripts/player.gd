## Protagonista (placeholder da enfermeira). Controle moderno (relativo à câmera)
## ou tanque, correr, mirar com mira automática e atirar.
class_name Player
extends CharacterBody3D

signal hurt_taken(hp: int)
signal died
signal shot(hit: bool)
signal no_ammo

const WALK := 1.7
const RUN := 3.8
const BACK := 1.0
const TURN := 2.8
const TURN_AIM := 2.0
const QUICK_TURN_TIME := 0.35
const MAX_HP := 100

var tank := false
var hp := MAX_HP
var ammo := 12
var aiming := false
var dead := false
var parts: Dictionary
var phase := 0.0
var aim_blend := 0.0
var fire_cd := 0.0
var stagger := 0.0
var knock := Vector3.ZERO
var quick_turn := 0.0
var flash := 0.0
var dead_t := 0.0
# controle moderno: direção da câmera usada para traduzir o direcional.
# Depois de um corte de câmera, mantém a direção antiga enquanto o jogador
# segurar o mesmo direcional (evita inverter o movimento no corte).
var move_yaw := 0.0
var pending_yaw := 0.0
var pending := false
var input_at_cut := Vector2.ZERO
var muzzle: MeshInstance3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)
	parts = Ps1.humanoid({
		"pele": Color(0.9, 0.74, 0.62), "roupa": Color(0.92, 0.92, 0.88), "calca": Color(0.9, 0.9, 0.86),
		"sapato": Color(0.85, 0.85, 0.82), "cabelo": Color(0.22, 0.13, 0.08), "saia": true, "touca": true,
		"detalhe": Color(0.75, 0.1, 0.1),
	})
	add_child(parts["root"])
	# arma na mão direita
	var arm_r: Node3D = parts["arm_r"]
	Ps1.box(arm_r, Vector3(0, -0.62, -0.06), Vector3(0.05, 0.1, 0.18), "liso", Color(0.12, 0.12, 0.13))
	muzzle = Ps1.box(arm_r, Vector3(0, -0.64, -0.22), Vector3(0.12, 0.12, 0.12), "liso", Color(1.0, 0.85, 0.4), 1.0, 1.0)
	muzzle.visible = false


func facing() -> Vector3:
	return Vector3(-sin(rotation.y), 0, -cos(rotation.y))


static func yaw_of(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


func input_vec() -> Vector2:
	return Input.get_vector("mv_esq", "mv_dir", "mv_tras", "mv_frente")


func on_camera_cut(cam_yaw: float, keep_direction: bool) -> void:
	var v := input_vec()
	if keep_direction and v.length() > 0.2:
		pending = true
		pending_yaw = cam_yaw
		input_at_cut = v
	else:
		pending = false
		move_yaw = cam_yaw


func teleport(pos: Vector3, yaw: float) -> void:
	global_position = pos
	rotation.y = yaw
	velocity = Vector3.ZERO
	quick_turn = 0.0
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = -0.1
	if dead:
		dead_t += delta
		(parts["body"] as Node3D).rotation.x = lerpf(0.0, PI * 0.5, clampf(dead_t / 0.6, 0, 1))
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		return
	fire_cd -= delta
	stagger -= delta
	flash = maxf(flash - delta * 8.0, 0.0)
	muzzle.visible = flash > 0.5
	var v := input_vec()
	if pending and (v.length() < 0.2 or v.distance_to(input_at_cut) > 0.6):
		pending = false
		move_yaw = pending_yaw
	var run := Input.is_action_pressed("correr")
	var want_aim := Input.is_action_pressed("mirar")
	if want_aim and not aiming and stagger <= 0.0:
		_auto_target()
	aiming = want_aim and stagger <= 0.0 and quick_turn <= 0.0
	var vel := Vector3.ZERO
	var spd01 := 0.0
	if stagger > 0.0:
		vel = knock
		knock = knock.move_toward(Vector3.ZERO, 10.0 * delta)
	elif quick_turn > 0.0:
		quick_turn -= delta
		rotation.y += PI * delta / QUICK_TURN_TIME
	elif aiming:
		rotation.y -= v.x * TURN_AIM * delta
		if Input.is_action_just_pressed("acao") and fire_cd <= 0.0:
			_fire()
	elif tank:
		rotation.y -= v.x * TURN * (1.25 if run else 1.0) * delta
		if v.y > 0.3:
			vel = facing() * (RUN if run else WALK)
			spd01 = 1.0 if not run else 1.6
		elif v.y < -0.3:
			if run and (Input.is_action_just_pressed("correr") or Input.is_action_just_pressed("mv_tras")):
				quick_turn = QUICK_TURN_TIME
			else:
				vel = -facing() * BACK
				spd01 = -0.6
		elif absf(v.x) > 0.3:
			spd01 = 0.3
	else:
		if v.length() > 0.2:
			var f := Vector3(-sin(move_yaw), 0, -cos(move_yaw))
			var r := Vector3(cos(move_yaw), 0, -sin(move_yaw))
			var d := (r * v.x + f * v.y).normalized()
			rotation.y = rotate_toward(rotation.y, yaw_of(d), 12.0 * delta)
			var k := minf(v.length(), 1.0)
			vel = d * (RUN if run else WALK) * k
			spd01 = k * (1.6 if run else 1.0)
	velocity.x = vel.x
	velocity.z = vel.z
	move_and_slide()
	# animação
	phase += delta * (6.0 + 4.0 * absf(spd01)) * signf(spd01 if spd01 != 0.0 else 1.0)
	aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, delta * 8.0)
	Ps1.animate(parts, phase, minf(absf(spd01), 1.4), aim_blend)
	if absf(spd01) < 0.01:
		phase = lerpf(phase, roundf(phase / PI) * PI, delta * 10.0)


func _auto_target() -> void:
	var best: Node3D = null
	var best_d := 10.0
	for e in get_tree().get_nodes_in_group("inimigo"):
		if not e.is_alive():
			continue
		var d: Vector3 = (e as Node3D).global_position - global_position
		d.y = 0
		var dist := d.length()
		if dist < best_d and facing().angle_to(d) < deg_to_rad(100):
			best = e
			best_d = dist
	if best:
		var dd := best.global_position - global_position
		rotation.y = yaw_of(dd)


func _fire() -> void:
	if ammo <= 0:
		fire_cd = 0.3
		no_ammo.emit()
		return
	ammo -= 1
	fire_cd = 0.45
	flash = 1.0
	var from := global_position + Vector3(0, 1.35, 0)
	var to := from + facing() * 16.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4, [get_rid()])
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	var hit := false
	if res and res.collider and res.collider.has_method("hit"):
		res.collider.hit(1, facing())
		hit = true
	shot.emit(hit)


func hurt(dmg: int, dir: Vector3) -> void:
	if dead:
		return
	hp = maxi(hp - dmg, 0)
	stagger = 0.5
	knock = dir.normalized() * 2.5
	aiming = false
	hurt_taken.emit(hp)
	if hp <= 0:
		dead = true
		died.emit()
