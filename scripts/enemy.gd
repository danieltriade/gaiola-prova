## Afogado. Estados da spec: caido (imóvel debaixo das redes) -> levantar ->
## perseguir devagar -> agarrar -> morto. Também: levar_dano.
## Usa arte/afogado.glb quando existe; senão, o boneco de caixas.
class_name Enemy
extends CharacterBody3D

signal killed(enemy_id: String)
signal rose

const MODEL := "res://arte/afogado.glb"
const GRAB_FRAME_T := 0.6  # quadro 9 de 15 a 15 qps

var cfg: Dictionary = {}
var enemy_id := ""
var hp := 4
var state := "parado"
var t := 0.0
var state_t := 0.0
var cd := 0.0
var hit_done := false
var knock := Vector3.ZERO
var flash := 0.0
var player: Player
var parts: Dictionary = {}
var model: Dictionary = {}
var anim: AnimationPlayer
var mats: Array[ShaderMaterial] = []
var col: CollisionShape3D
var voz: AudioStreamPlayer3D  # loop de pingar / respiração
var step_acc := 0.0
var raiz_t := 5.0
var jaw_sk: Skeleton3D
var jaw := -1
## Lente da câmera ativa (main.gd atualiza a cada quadro; INF = nenhuma).
## Rodada 12c: o afogado não entra a menos de lente_raio_m (no chão) da lente,
## o mesmo critério da enfermeira. Quem estiver dentro no corte de câmera só anda para fora.
var lente := Vector3.INF


func _ready() -> void:
	add_to_group("inimigo")
	collision_layer = 4
	collision_mask = 1 | 2
	hp = int(cfg.get("vida", 4))
	col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	col.shape = cap
	col.position.y = 0.875
	add_child(col)
	model = Ps1.load_model(MODEL, ["caido", "parado", "andar_lento", "agarrando_loop", "agarrando"])
	if model.is_empty():
		parts = Ps1.humanoid({
			"pele": Color(1, 1, 1), "tex_pele": "pele_afogado", "roupa": Color(0.22, 0.27, 0.25), "tex_roupa": "trapo",
			"calca": Color(0.16, 0.18, 0.2), "sapato": Color(0.1, 0.1, 0.1), "cabelo": Color(0.08, 0.1, 0.09),
			"olho": Color(0.85, 0.9, 0.7), "olho_brilho": 0.7, "escala": 1.06,
		})
		add_child(parts["root"])
		for mi in (parts["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
			mats.append((mi as MeshInstance3D).material_override)
	else:
		add_child(model["root"])
		anim = model["anim"]
		mats = model["mats"]
		# sombra redonda
		Ps1.blob_shadow(self, 0.36)
	t = randf() * 10.0
	voz = AudioStreamPlayer3D.new()
	voz.unit_size = 2.5
	voz.max_distance = 16.0
	voz.attenuation_filter_cutoff_hz = 20500.0
	voz.position.y = 1.5
	add_child(voz)


func _play(a: String, speed := 1.0) -> void:
	if anim:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		anim.play(a, 0.12)
		anim.speed_scale = speed


## Laço do agarrão. O Godot importa "agarrando_loop" como "agarrando" (tira o
## sufixo _loop e marca o laço); aceita os dois nomes.
func _clip_agarrando() -> String:
	if anim == null:
		return ""
	for n in ["agarrando_loop", "agarrando"]:
		if anim.has_animation(n):
			return n
	return ""


## Toca o laço do agarrão na mesma fase do agarrada da enfermeira.
func _agarrando_sync() -> void:
	var c := _clip_agarrando()
	if c == "":
		return
	var pa: AnimationPlayer = player.anim if player else null
	var L := anim.get_animation(c).length
	var fase := -1.0
	if pa and pa.current_animation == "agarrada":
		fase = fmod(pa.current_animation_position, L)
	if anim.current_animation != c:
		anim.play(c, 0.12)
		anim.speed_scale = 1.0
		if fase >= 0.0:
			anim.seek(fase, false)
	elif fase >= 0.0:
		var dif := fposmod(anim.current_animation_position - fase + L * 0.5, L) - L * 0.5
		if absf(dif) > 0.04:
			anim.seek(fase, false)


## Diferença de fase (s) entre o laço dele e o agarrada dela, para os testes.
func fase_agarrao() -> float:
	var c := _clip_agarrando()
	if c == "" or player == null or player.anim == null or anim.current_animation != c or player.anim.current_animation != "agarrada":
		return -1.0
	var L := anim.get_animation(c).length
	return absf(fposmod(anim.current_animation_position - player.anim.current_animation_position + L * 0.5, L) - L * 0.5)


## Abertura da mandíbula em graus (para os testes).
func boca_graus() -> float:
	if jaw_sk == null:
		var sks := find_children("*", "Skeleton3D", true, false)
		if not sks.is_empty():
			jaw_sk = sks[0]
			jaw = jaw_sk.find_bone("mandibula")
	if jaw_sk == null or jaw < 0:
		return -1.0
	return rad_to_deg(jaw_sk.get_bone_rest(jaw).basis.get_rotation_quaternion().angle_to(jaw_sk.get_bone_pose_rotation(jaw)))


func anim_name() -> String:
	return String(anim.current_animation) if anim else ""


func uses_model() -> bool:
	return anim != null


func is_alive() -> bool:
	return state != "morto"


## Pode ser alvo da mira? Caído debaixo das redes, não.
func is_targetable() -> bool:
	return state != "morto" and state != "caido" and state != "levantar"


## Sem corpo sólido (caído, levantando, morto): a cápsula continua ligada para
## segurar o afogado no chão (mask 1), mas some da camada 4, então a
## protagonista e os tiros passam. Antes a cápsula era desligada e a gravidade
## o fazia atravessar o chão (o "inimigo invisível" da rodada 3).
func _set_solid(on: bool) -> void:
	collision_layer = 4 if on else 0
	collision_mask = (1 | 2) if on else 1


func start_lying() -> void:
	_set_state("caido")
	_set_solid(false)
	if anim:
		_play("caido")
		anim.seek(randf() * 2.0, true)
	else:
		(parts["body"] as Node3D).rotation.x = -PI * 0.5
		(parts["body"] as Node3D).position.y = 0.15


func wake() -> void:
	if state != "caido":
		return
	_set_state("levantar")
	_play("levantar")
	_sfx("afo_levantar")
	rose.emit()


func set_dead_pose() -> void:
	_set_state("morto")
	_set_solid(false)
	if anim:
		_play("morrer")
		anim.seek(anim.current_animation_length, true)
	else:
		(parts["body"] as Node3D).rotation.x = -PI * 0.5
		(parts["body"] as Node3D).position.y = 0.15
	_poca()


func _set_state(s: String) -> void:
	state = s
	state_t = 0.0
	hit_done = false


func _fwd() -> Vector3:
	return Vector3(-sin(rotation.y), 0, -cos(rotation.y))


func _can_see_player() -> bool:
	var from := global_position + Vector3(0, 1.5, 0)
	var to := player.global_position + Vector3(0, 1.2, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _poca() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Ps1.box_mesh(Vector3(1.3, 0.01, 1.0), 1.3)
	mi.material_override = Ps1.mat("lodo")
	mi.position = Vector3(0, 0.008, -0.35)
	add_child(mi)


func grab_range() -> float:
	# alcance medido da frente do corpo: soma os raios dos dois corpos
	return float(cfg.get("alcance_agarrar_m", 0.8)) + 0.3 + 0.28 - 0.2


func _physics_process(delta: float) -> void:
	t += delta
	state_t += delta
	cd -= delta
	flash = maxf(flash - delta * 6.0, 0.0)
	for m in mats:
		m.set_shader_parameter("hit_flash", flash)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = -0.1
	var vel := Vector3.ZERO
	var to_p := Vector3.ZERO
	var dist := 99.0
	if player:
		to_p = player.global_position - global_position
		to_p.y = 0
		dist = to_p.length()
	var spd01 := 0.0
	var droop := 0.0
	var speed: float = cfg.get("velocidade_m_s", 1.0)
	match state:
		"caido", "morto":
			pass
		"levantar":
			var dur := anim.current_animation_length if anim else 2.0
			if not anim:
				var k := clampf(state_t / dur, 0, 1)
				(parts["body"] as Node3D).rotation.x = lerpf(-PI * 0.5, 0.0, k)
				(parts["body"] as Node3D).position.y = 0.15 * (1.0 - k)
			if state_t >= dur:
				_set_solid(true)
				_set_state("perseguir")
				_play("andar_lento", speed / float(cfg.get("animacao_andar_m_s", 0.45)))
		"parado":
			if player and not player.dead and dist < float(cfg.get("visao_m", 9.0)) and int(t * 10) % 5 == 0 and _can_see_player():
				_set_state("perseguir")
				_play("andar_lento", speed / float(cfg.get("animacao_andar_m_s", 0.45)))
		"perseguir":
			if player.dead:
				_set_state("parado")
				_play("parado")
			else:
				rotation.y = rotate_toward(rotation.y, Player.yaw_of(to_p), 2.2 * delta)
				vel = _fwd() * speed
				spd01 = 0.7
				droop = -0.25
				if anim and anim.current_animation != "andar_lento":
					_play("andar_lento", speed / float(cfg.get("animacao_andar_m_s", 0.45)))
				if dist < grab_range() and cd <= 0.0 and not player.grabbed:
					_set_state("atacar")
					_play("agarrar")
		"atacar":
			droop = lerpf(-0.25, 0.35, clampf(state_t / GRAB_FRAME_T, 0, 1))
			if state_t > 0.45 and state_t < GRAB_FRAME_T:
				vel = _fwd() * 1.2
			if state_t >= GRAB_FRAME_T and not hit_done:
				hit_done = true
				if dist < grab_range() + 0.35 and _fwd().angle_to(to_p) < deg_to_rad(60) and not player.dead and not player.grabbed:
					player.start_grab(self, cfg)
					_set_state("segurando")
			if state == "atacar" and state_t >= (anim.current_animation_length if anim and anim.current_animation == "agarrar" else 1.0):
				cd = 0.8
				_set_state("perseguir")
		"segurando":
			droop = 0.35
			# rodada 13: laço agarrando_loop (0,8 s, mesmo período do agarrada dela), na mesma
			# fase do agarrada. Substitui o congelamento do último quadro do agarrar e a
			# mandíbula por código (o clipe já morde, de 6 a 40 graus).
			_agarrando_sync()
			if dist > 0.05:
				rotation.y = rotate_toward(rotation.y, Player.yaw_of(to_p), 10.0 * delta)
				vel = to_p / dist * clampf((dist - float(cfg.get("agarrao_distancia_m", 0.9))) * 6.0, -2.0, 2.0)
			if not player.grabbed:
				cd = float(cfg.get("espera_depois_do_agarrao_s", 2.0))
				knock = -_fwd() * 1.5
				_set_state("recuar")
				_play("parado")
		"recuar":
			vel = knock
			knock = knock.move_toward(Vector3.ZERO, 4.0 * delta)
			if state_t >= 0.8:
				_set_state("perseguir")
		"cambalear":
			vel = knock
			knock = knock.move_toward(Vector3.ZERO, 6.0 * delta)
			if not anim:
				(parts["body"] as Node3D).rotation.x = -0.25 * (1.0 - state_t / 0.6)
			if state_t >= 0.6:
				if not anim:
					(parts["body"] as Node3D).rotation.x = 0
				_set_state("perseguir")
	if state == "morto" and not anim:
		var k2 := clampf(state_t / 0.7, 0, 1)
		(parts["body"] as Node3D).rotation.x = lerpf(0.0, -PI * 0.5, k2 * k2)
		(parts["body"] as Node3D).position.y = 0.15 * k2
	if not anim and state not in ["morto", "caido", "levantar"]:
		Ps1.animate(parts, t * 4.0, spd01, 0.0, droop + 1.1)
	vel = _trava_lente(vel)
	velocity.x = vel.x
	velocity.z = vel.z
	var before := global_position
	move_and_slide()
	_sound(delta, before)
	if global_position.y < -0.3 or global_position.y > 0.5:
		push_warning("afogado fora do chão (y=%.2f), recolocado" % global_position.y)
		global_position.y = 0.0
		velocity.y = 0.0


func _lente_raio() -> float:
	return float(cfg.get("lente_raio_m", 2.6))


## Direção para a protagonista contornando o disco da lente ativa: dentro da faixa
## de 0,6 m em volta do disco, tira a parte que entra (escorrega pela borda).
func _desvio_lente(want: Vector3) -> Vector3:
	if lente == Vector3.INF or want.length() < 0.001:
		return want
	var o := Vector3(global_position.x - lente.x, 0, global_position.z - lente.z)
	var d := o.length()
	var r := _lente_raio()
	if d >= r + 0.6 or d < 0.001:
		return want
	var out := o / d
	var w := want.normalized()
	var radial := w.dot(out)
	if radial >= 0.0:
		return w
	var k := clampf((r + 0.6 - d) / 0.6, 0.0, 1.0)
	var tg := w - out * radial * k
	if tg.length() < 0.05:  # protagonista bem atrás do disco: escolhe um lado
		tg = Vector3(-out.z, 0, out.x)
	return tg.normalized()


## Trava dura: nenhum movimento que aproxime da lente quando já está no limite.
func _trava_lente(v: Vector3) -> Vector3:
	if lente == Vector3.INF or state in ["caido", "morto", "levantar"]:
		return v
	var o := Vector3(global_position.x - lente.x, 0, global_position.z - lente.z)
	var d := o.length()
	if d >= _lente_raio() + 0.05 or d < 0.001:
		return v
	var out := o / d
	var radial := v.dot(out)
	if radial < 0.0:
		v -= out * radial
	return v


func dist_lente() -> float:
	if lente == Vector3.INF:
		return 99.0
	return Vector2(global_position.x - lente.x, global_position.z - lente.z).length()


## part = "cabeça", "corpo" ou "pernas" (Player.shot_part)
func hit(part: String, dir: Vector3) -> void:
	if not is_targetable():
		return
	var head := part == "cabeça"
	var dmg: int = int(cfg.get({"cabeça": "dano_tiro_cabeca", "pernas": "dano_tiro_pernas"}.get(part, "dano_tiro_corpo"), 1))
	if head:
		dmg = int(cfg.get("dano_tiro_cabeca", 2))
	hp -= dmg
	flash = 0.6
	if hp <= 0:
		_sfx("afo_morte")
		if Som.inst:
			Som.inst.loop(voz, "", 0.3)
		_set_state("morto")
		_play("morrer")
		_set_solid(false)
		_poca()
		killed.emit(enemy_id)
		return
	if Som.inst:
		Som.inst.one(Som.inst.pick("afo_dano", 2), self, 3.0, 18.0, 0.9 if head else 0.92, 0.9 if head else 1.04)
	if state == "segurando":
		return
	knock = dir.normalized() * 0.8
	_set_state("cambalear")
	_play("levar_dano")


# ---------------------------------------------------------------- som

func _sfx(n: String) -> void:
	if Som.inst:
		Som.inst.one(n, self, 3.0, 18.0, 0.92, 1.04)


## Loop pelo estado (caído pinga, de pé respira), passos a cada 0,6 m e
## estalo de raízes a cada 4 a 8 s. Chamado todo quadro: só troca quando muda.
func _sound(delta: float, before: Vector3) -> void:
	var s := Som.inst
	if s == null:
		return
	var want := ""
	if state == "caido":
		want = "afo_pingar_loop"
	elif state in ["perseguir", "parado", "cambalear", "recuar", "atacar", "segurando"]:
		want = "afo_respiracao_loop"
	elif state == "morto":
		want = String(voz.get_meta("som", ""))  # já em fade
	if state != "morto":
		s.loop(voz, want)
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if state in ["perseguir", "atacar"] and moved > 0.0:
		step_acc += moved
		if step_acc >= 0.6:
			step_acc = 0.0
			s.one(s.pick("afo_passo_molhado", 4), self, 3.0, 18.0, 0.92, 1.04)
	if state not in ["caido", "morto", "levantar"]:
		raiz_t -= delta
		if raiz_t <= 0.0:
			raiz_t = randf_range(4.0, 8.0)
			s.one(s.pick("afo_raizes_estalo", 2), self, 2.0, 12.0, 0.92, 1.04)
