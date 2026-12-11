## Protagonista (enfermeira). Controle moderno (relativo à câmera, com trava
## de direção no corte) ou tanque; correr; mirar parada com ajuste
## alto/meio/baixo; revólver de 6 com recarga instantânea; pode ser agarrada.
## Usa arte/enfermeira.glb quando existe; senão, o boneco de caixas.
class_name Player
extends CharacterBody3D

signal hurt_taken(hp: int)
signal died
signal shot(hit: bool)
signal no_ammo
signal reloaded
signal grab_changed(on: bool)

const MODEL := "res://arte/enfermeira.glb"
const BACK := 1.0
const TURN := 2.8
const TURN_AIM := 2.0
const QUICK_TURN_TIME := 0.35
const AIM_HEIGHTS := [0.55, 1.15, 1.55]  # baixo, meio, alto (altura do alvo)

var cfg: Dictionary = {}
var walk := 2.0
var anim_walk := 0.875  # m/s da animação andar (dados)
var anim_run := 2.13  # m/s da animação correr (dados)
var run_speed := 3.5
var tank := false
var hp := 100
var max_hp := 100
var cylinder := 6
var cylinder_max := 6
var reserve := 0
var aiming := false
var aim_level := 1  # 0 baixo, 1 meio, 2 alto
var dead := false
var grabbed := false
var grab_t := 0.0
var grab_dps := 15.0
var grab_tap := 0.2
var grabber: Node3D
var parts: Dictionary = {}
var model: Dictionary = {}
var anim: AnimationPlayer
var muzzle_bone := -1
var skel: Skeleton3D
var phase := 0.0
var aim_blend := 0.0
var fire_cd := 0.0
var stagger := 0.0
var knock := Vector3.ZERO
var quick_turn := 0.0
var flash := 0.0
var dead_t := 0.0
var move_yaw := 0.0
var pending_yaw := 0.0
var pending := false
var input_at_cut := Vector2.ZERO
var muzzle: MeshInstance3D
var shot_t := 0.0


func setup(c: Dictionary) -> void:
	cfg = c
	walk = c.get("andar_m_s", 2.0)
	run_speed = c.get("correr_m_s", 3.5)
	anim_walk = c.get("animacao_andar_m_s", 0.875)
	anim_run = c.get("animacao_correr_m_s", 2.13)
	max_hp = int(c.get("vida", 100))
	hp = max_hp
	cylinder_max = int(c.get("tambor", 6))
	cylinder = int(c.get("balas_no_tambor_inicio", 6))
	reserve = int(c.get("balas_reserva_inicio", 0))


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.67
	col.shape = cap
	col.position.y = 0.835
	add_child(col)
	model = Ps1.load_model(MODEL, ["parada", "andar", "correr", "mirar_parada"])
	if model.is_empty():
		parts = Ps1.humanoid({
			"pele": Color(0.9, 0.74, 0.62), "roupa": Color(0.92, 0.92, 0.88), "calca": Color(0.9, 0.9, 0.86),
			"sapato": Color(0.85, 0.85, 0.82), "cabelo": Color(0.22, 0.13, 0.08), "saia": true, "touca": true,
			"detalhe": Color(0.75, 0.1, 0.1),
		})
		add_child(parts["root"])
		var arm_r: Node3D = parts["arm_r"]
		Ps1.box(arm_r, Vector3(0, -0.62, -0.06), Vector3(0.05, 0.1, 0.18), "liso", Color(0.12, 0.12, 0.13))
		muzzle = Ps1.box(arm_r, Vector3(0, -0.64, -0.22), Vector3(0.12, 0.12, 0.12), "liso", Color(1.0, 0.85, 0.4), 1.0, 1.0)
	else:
		add_child(model["root"])
		anim = model["anim"]
		var sk := (model["model"] as Node).find_children("*", "Skeleton3D", true, false)
		if sk.size() > 0:
			skel = sk[0]
			muzzle_bone = skel.find_bone("boca_cano")
		muzzle = Ps1.box(self, Vector3.ZERO, Vector3(0.12, 0.12, 0.12), "liso", Color(1.0, 0.85, 0.4), 1.0, 1.0)
		var sh := MeshInstance3D.new()
		sh.mesh = Ps1.cylinder_mesh(0.34, 0.01, 8)
		sh.material_override = Ps1.mat("liso", Color(0, 0, 0), 1.0)
		sh.position.y = 0.012
		add_child(sh)
		_play("parada")
	muzzle.visible = false


func _play(a: String, speed := 1.0) -> void:
	if anim and (anim.current_animation != a or not anim.is_playing()):
		anim.play(a, 0.1)
	if anim:
		anim.speed_scale = speed


## Pausas da física (texto na tela, troca de sala): para a animação de andar
## não ficar tocando no lugar.
func idle_pose() -> void:
	if anim and not dead:
		_play("parada")


func anim_name() -> String:
	return String(anim.current_animation) if anim else ""


func facing() -> Vector3:
	return Vector3(-sin(rotation.y), 0, -cos(rotation.y))


static func yaw_of(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


func input_vec() -> Vector2:
	return Input.get_vector("mv_esq", "mv_dir", "mv_tras", "mv_frente")


func ammo_total() -> int:
	return cylinder + reserve


func add_reserve(n: int) -> void:
	reserve += n
	if cylinder == 0:
		_reload()


func _reload() -> void:
	var n := mini(cylinder_max - cylinder, reserve)
	if n > 0:
		cylinder += n
		reserve -= n
		reloaded.emit()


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


func start_grab(by: Node3D, ecfg: Dictionary) -> void:
	if dead or grabbed:
		return
	grabbed = true
	grabber = by
	grab_t = float(ecfg.get("agarrao_duracao_s", 1.5))
	grab_dps = float(ecfg.get("agarrao_dano_por_s", 15))
	grab_tap = float(ecfg.get("soltar_por_toque_s", 0.2))
	aiming = false
	var d := by.global_position - global_position
	d.y = 0
	rotation.y = yaw_of(d)
	grab_changed.emit(true)
	if anim:
		_play("levar_dano")
	hurt(int(ecfg.get("mordida_dano", 20)), -d, false)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = -0.1
	flash = maxf(flash - delta * 8.0, 0.0)
	muzzle.visible = flash > 0.5
	if muzzle.visible and skel and muzzle_bone >= 0:
		muzzle.global_position = skel.global_transform * skel.get_bone_global_pose(muzzle_bone).origin
	if dead:
		dead_t += delta
		if not anim:
			(parts["body"] as Node3D).rotation.x = lerpf(0.0, PI * 0.5, clampf(dead_t / 0.6, 0, 1))
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		return
	if grabbed:
		grab_t -= delta
		if Input.is_action_just_pressed("acao"):
			grab_t -= grab_tap
		var acc: float = get_meta("dmg_acc", 0.0) + grab_dps * delta
		if acc >= 1.0:
			hurt(int(acc), Vector3.ZERO, false)
			acc -= int(acc)
		set_meta("dmg_acc", acc)
		if grab_t <= 0.0 and not dead:
			grabbed = false
			if not anim:
				(parts["body"] as Node3D).rotation.z = 0.0
			grab_changed.emit(false)
			if grabber:
				var away := global_position - grabber.global_position
				away.y = 0
				knock = away.normalized() * 2.5
				stagger = 0.35
		if not anim:
			(parts["body"] as Node3D).rotation.z = sin(Time.get_ticks_msec() * 0.03) * 0.08
		elif grabbed and not dead and not anim.is_playing():
			# sem animação própria de agarrada (pendência do Diretor de Arte): repete o golpe
			anim.play("levar_dano", 0.1)
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		return
	fire_cd -= delta
	stagger -= delta
	shot_t -= delta
	var v := input_vec()
	if pending and (v.length() < 0.2 or v.distance_to(input_at_cut) > 0.6):
		pending = false
		move_yaw = pending_yaw
	var run := Input.is_action_pressed("correr")
	var want_aim := Input.is_action_pressed("mirar")
	if want_aim and not aiming and stagger <= 0.0:
		_auto_target()
	aiming = want_aim and stagger <= 0.0 and quick_turn <= 0.0
	if Input.is_action_just_pressed("recarregar"):
		_reload()
	var vel := Vector3.ZERO
	var spd := 0.0
	if stagger > 0.0:
		vel = knock
		knock = knock.move_toward(Vector3.ZERO, 10.0 * delta)
	elif quick_turn > 0.0:
		quick_turn -= delta
		rotation.y += PI * delta / QUICK_TURN_TIME
	elif aiming:
		rotation.y -= v.x * TURN_AIM * delta
		aim_level = 2 if v.y > 0.5 else (0 if v.y < -0.5 else 1)
		if Input.is_action_just_pressed("acao") and fire_cd <= 0.0:
			_fire()
	elif tank:
		rotation.y -= v.x * TURN * (1.25 if run else 1.0) * delta
		if v.y > 0.3:
			spd = run_speed if run else walk
			vel = facing() * spd
		elif v.y < -0.3:
			if run and (Input.is_action_just_pressed("correr") or Input.is_action_just_pressed("mv_tras")):
				quick_turn = QUICK_TURN_TIME
			else:
				vel = -facing() * BACK
				spd = -BACK
	else:
		if v.length() > 0.2:
			var f := Vector3(-sin(move_yaw), 0, -cos(move_yaw))
			var r := Vector3(cos(move_yaw), 0, -sin(move_yaw))
			var d := (r * v.x + f * v.y).normalized()
			rotation.y = rotate_toward(rotation.y, yaw_of(d), 12.0 * delta)
			var k := minf(v.length(), 1.0)
			spd = (run_speed if run else walk) * k
			vel = d * spd
	velocity.x = vel.x
	velocity.z = vel.z
	move_and_slide()
	_animate(delta, spd, run)


func _animate(delta: float, spd: float, run: bool) -> void:
	if anim:
		if stagger > 0.0 and anim.current_animation == "levar_dano":
			return
		if aiming:
			if shot_t > 0.0:
				_play("atirar")
			elif anim.current_animation == "mirar" and anim.is_playing():
				pass
			elif anim.current_animation != "mirar_parada":
				_play("mirar" if anim.current_animation not in ["atirar", "mirar"] else "mirar_parada")
		elif absf(spd) > 0.1:
			if run and absf(spd) > walk + 0.1:
				_play("correr", absf(spd) / anim_run)
			else:
				_play("andar", signf(spd) * absf(spd) / anim_walk)
		else:
			_play("parada")
		return
	var spd01 := spd / walk
	phase += delta * (6.0 + 4.0 * absf(spd01)) * signf(spd01 if spd01 != 0.0 else 1.0)
	aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, delta * 8.0)
	Ps1.animate(parts, phase, minf(absf(spd01), 1.4), aim_blend, (aim_level - 1) * -0.25 * aim_blend)
	if absf(spd01) < 0.01:
		phase = lerpf(phase, roundf(phase / PI) * PI, delta * 10.0)


func _auto_target() -> void:
	var best: Node3D = null
	var best_d := 10.0
	for e in get_tree().get_nodes_in_group("inimigo"):
		if not e.is_targetable():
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
	if cylinder <= 0:
		_reload()
		if cylinder <= 0:
			fire_cd = 0.3
			no_ammo.emit()
			return
	cylinder -= 1
	fire_cd = 0.5
	flash = 1.0
	shot_t = 0.25
	var h: float = AIM_HEIGHTS[aim_level]
	var from := global_position + Vector3(0, 1.3, 0)
	var to := global_position + facing() * 16.0 + Vector3(0, h, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4, [get_rid()])
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	var hit := false
	if res and res.collider and res.collider.has_method("hit"):
		res.collider.hit(aim_level == 2, facing())
		hit = true
	if cylinder == 0:
		_reload()  # recarga instantânea (spec)
	shot.emit(hit)


func hurt(dmg: int, dir: Vector3, react := true) -> void:
	if dead:
		return
	hp = maxi(hp - dmg, 0)
	if react:
		stagger = 0.5
		knock = dir.normalized() * 2.5
		aiming = false
		if anim:
			_play("levar_dano")
	hurt_taken.emit(hp)
	if hp <= 0:
		dead = true
		grabbed = false
		if anim:
			_play("morrer")
		died.emit()
