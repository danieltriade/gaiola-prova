## Raiz do jogo: lê dados/prova.json, monta a sala a partir dos dados, troca
## câmeras fixas pela posição, examináveis, chave, porta trancada, HUD e FPS.
## O 3D roda num SubViewport de 320x240 ampliado sem filtro.
extends Control

const RENDER_SIZE := Vector2i(320, 240)
const DATA_PATH := "res://dados/prova.json"

var data: Dictionary = {}
var svp: SubViewport
var world: Node3D
var room_node: Node3D
var player: Player
var room_id := ""
var room: Dictionary
var cams: Array = []  # [{cam: Camera3D, zona: Rect2}]
var active_cam := -1
var key_mesh: Node3D
var redes: Array = []
var som: Som
var ouvido: AudioListener3D
var radio_player: AudioStreamPlayer3D
var rede_player: AudioStreamPlayer3D
var door_node: Node3D
## Rodada 12c: a porta abre até encostar na parede de dentro da enfermaria
## (antes 68 graus, ficava escura em primeiro plano na segunda câmera).
const PORTA_ABERTA_GRAUS := 170.0
var afogado_lente_min := 99.0  # menor distância (no chão) do afogado de pé até a lente ativa, para os testes
var afogado_lente_min_corte := 99.0  # idem, só no 1,5 s depois de um corte de câmera (ele pode já estar dentro do disco)
var t_corte := -99.0
var room_markers: Dictionary = {}
var portas: Array = []
var exames: Array = []
var lamp_colors: Array = []
var luzes_sala := 0  # luzes pontuais pedidas pela sala (o shader só tem 3)
var piscas: Array = []  # luzes com extras pisca: {slot, chama, t, k}; tubo apaga, lampião oscila
var lampiao: Node3D  # balança em pêndulo (extras do nó lampiao); a luz_lampiao vai junto
var lampiao_cfg := {}
# estado do mundo (sobrevive à troca de sala)
var dead_enemies := {}
var has_key := false
var key_taken := false
var enemy_awake := false
var door_unlocked := false
var transitioning := false
var near_door: Dictionary = {}
var near_exam: Dictionary = {}
var text_open := false
var text_then: Callable

var screen: TextureRect
var fade: ColorRect
var red: ColorRect
var text_box: PanelContainer
var text_label: Label
var lbl_status: Label
var lbl_mode: Label
var lbl_prompt: Label
var lbl_title: Label
var lbl_help: Label
var lbl_fps: Label
var lbl_dead: Label
var title_t := 0.0
var linha_do_meio_z := 8.3
var lbl_debug: Label
var show_debug := false
var prompt_t := 0.0
var show_fps := false
var t_game := 0.0

var fps_frames := 0
var fps_time := 0.0
var fps_now := 0.0
var fps_min := 999.0
var frame_ms_max := 0.0
var frame_ms_max_win := 0.0
const FPS_JANELA_S := 5  # média e mínimo dos últimos 5 s (um balde por segundo)
var fps_baldes: Array = []  # [[quadros, segundos, pior_ms], ...]
var fps_media := 0.0
var fps_min_janela := 0.0
var pior_ms_janela := 0.0
var js_t := 0.0


func _ready() -> void:
	data = _load_data()
	linha_do_meio_z = float(data.get("linha_do_meio_z", 8.3))
	Ps1.anim_step = String(data.get("animacao_interpolacao", "linear")) == "degrau"
	_setup_input()
	_build_ui()
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		if q is String and (q as String).contains("fps"):
			show_fps = true
		if q is String and (q as String).contains("nitido"):
			_set_nitido(true)

	lbl_fps.visible = show_fps
	som = Som.new()
	som.name = "Som"
	add_child(som)
	Som.inst = som
	ouvido = AudioListener3D.new()
	world.add_child(ouvido)
	ouvido.make_current()
	_start_game()
	# no navegador o som só começa depois do primeiro clique ou tecla
	if not OS.has_feature("web"):
		_ligar_som()


func _input(event: InputEvent) -> void:
	if not som.on and event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch):
		_ligar_som()
	if event is InputEventMouseMotion and player:
		player.mouse_moved((event as InputEventMouseMotion).relative)


func _load_data() -> Dictionary:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("sem " + DATA_PATH)
		return {"protagonista": {}, "afogado": {}, "textos": {}}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func _txt(id: String) -> String:
	return String((data.get("textos", {}) as Dictionary).get(id, id))


func _start_game() -> void:
	dead_enemies.clear()
	has_key = false
	key_taken = false
	enemy_awake = false
	door_unlocked = false
	text_open = false
	text_box.visible = false
	if player:
		player.queue_free()
	player = Player.new()
	player.name = "Protagonista"
	player.setup(data.get("protagonista", {}))
	player.died.connect(_on_player_died)
	player.hurt_taken.connect(_on_player_hurt)
	player.no_ammo.connect(func():
		_prompt("Sem balas", 1.2)
		som.one("enf_revolver_vazio", player))
	player.reloaded.connect(func():
		_prompt("Recarregou", 0.8)
		som.one("enf_revolver_recarga", player))
	player.shot.connect(func(_hit: bool):
		som.one("enf_revolver_tiro", player, 4.0, 30.0)
		som.duck(-3.0, 1.0))
	som.reset()
	player.grab_changed.connect(func(on: bool):
		if on:
			_prompt("Aperte E repetido para se soltar", 2.0))
	lbl_dead.visible = false
	_load_room("sala1", Vector3.INF, 0.0)
	_show_help(9.0)
	fade.color.a = 1.0
	create_tween().tween_property(fade, "color:a", 0.0, 0.8)


# ---------------------------------------------------------------- entrada

func _setup_input() -> void:
	var K := func(k: Key) -> InputEvent:
		var e := InputEventKey.new()
		e.physical_keycode = k
		return e
	var J := func(b: JoyButton) -> InputEvent:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		return e
	var A := func(axis: JoyAxis, v: float) -> InputEvent:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = v
		return e
	var M := func(b: MouseButton) -> InputEvent:
		var e := InputEventMouseButton.new()
		e.button_index = b
		return e
	var actions := {
		"mv_frente": [K.call(KEY_W), K.call(KEY_UP), J.call(JOY_BUTTON_DPAD_UP), A.call(JOY_AXIS_LEFT_Y, -1.0)],
		"mv_tras": [K.call(KEY_S), K.call(KEY_DOWN), J.call(JOY_BUTTON_DPAD_DOWN), A.call(JOY_AXIS_LEFT_Y, 1.0)],
		"mv_esq": [K.call(KEY_A), K.call(KEY_LEFT), J.call(JOY_BUTTON_DPAD_LEFT), A.call(JOY_AXIS_LEFT_X, -1.0)],
		"mv_dir": [K.call(KEY_D), K.call(KEY_RIGHT), J.call(JOY_BUTTON_DPAD_RIGHT), A.call(JOY_AXIS_LEFT_X, 1.0)],
		"correr": [K.call(KEY_SHIFT), J.call(JOY_BUTTON_B)],
		"mirar": [K.call(KEY_K), M.call(MOUSE_BUTTON_RIGHT), J.call(JOY_BUTTON_RIGHT_SHOULDER), A.call(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"acao": [K.call(KEY_SPACE), K.call(KEY_J), K.call(KEY_E), K.call(KEY_ENTER), M.call(MOUSE_BUTTON_LEFT), J.call(JOY_BUTTON_A), A.call(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"recarregar": [K.call(KEY_Q), J.call(JOY_BUTTON_X)],
		"trocar_controle": [K.call(KEY_T), J.call(JOY_BUTTON_BACK)],
		"ajuda": [K.call(KEY_F1), K.call(KEY_H)],
		"mostrar_fps": [K.call(KEY_F3)],
		"nitido": [K.call(KEY_F5)],
		"modo_teste": [K.call(KEY_F4), K.call(KEY_TAB)],
		"efeito_ps1": [K.call(KEY_F2)],
		"recomecar": [K.call(KEY_R), J.call(JOY_BUTTON_START)],
	}
	for a in actions:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.35)
		for e in actions[a]:
			InputMap.action_add_event(a, e)


# ---------------------------------------------------------------- interface

func _label(size: int, align: HorizontalAlignment, color := Color(0.88, 0.86, 0.8)) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 6
	ls.outline_color = Color(0, 0, 0, 0.9)
	l.label_settings = ls
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	svp = SubViewport.new()
	svp.size = RENDER_SIZE
	svp.msaa_3d = Viewport.MSAA_DISABLED
	svp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)
	world = Node3D.new()
	world.name = "Mundo"
	svp.add_child(world)
	svp.audio_listener_enable_3d = true
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0)
	env.environment = e
	world.add_child(env)
	screen = TextureRect.new()
	screen.texture = svp.get_texture()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	red = ColorRect.new()
	red.color = Color(0.6, 0.0, 0.0, 0.0)
	red.set_anchors_preset(Control.PRESET_FULL_RECT)
	red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(red)
	lbl_title = _label(30, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_title.position = Vector2(0, 40)
	lbl_title.size = Vector2(960, 40)
	lbl_status = _label(22, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_status.position = Vector2(24, 664)
	lbl_status.size = Vector2(520, 40)
	lbl_mode = _label(18, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.7, 0.7, 0.66))
	lbl_mode.position = Vector2(480, 668)
	lbl_mode.size = Vector2(456, 40)
	lbl_prompt = _label(22, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_prompt.position = Vector2(0, 610)
	lbl_prompt.size = Vector2(960, 40)
	lbl_fps = _label(18, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.6, 1.0, 0.6))
	lbl_fps.position = Vector2(560, 12)
	lbl_fps.size = Vector2(388, 84)
	lbl_help = _label(18, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_help.position = Vector2(24, 96)
	lbl_help.size = Vector2(640, 400)
	lbl_help.text = "\n".join([
		"GAIOLA - sala de prova",
		"",
		"Andar: WASD ou setas      Correr: Shift",
		"Examinar, pegar, abrir porta: E, Espaço ou clique",
		"Mirar: segure botão direito, K ou R1/RB (para e vira para o afogado)",
		"Mirando: segure W/S ou setas = mirar alto/baixo (soltou, volta ao meio)",
		"         A/D = girar devagar no lugar      (o mouse não mexe a mira)",
		"Atirar (mirando): clique, Espaço, J ou X/A     Recarregar: Q",
		"Agarrada: aperte E repetido para se soltar",
		"T: controle moderno / tanque (trás + Shift = meia-volta)",
		"F1: esta ajuda   F2: efeito PS1   F3: FPS   F5: imagem nítida (teste)",
		"F4 ou Tab: modo de teste (estado e animação)   R: reiniciar a sala",
	])
	lbl_debug = _label(16, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.95, 0.5))
	lbl_debug.position = Vector2(16, 12)
	lbl_debug.size = Vector2(620, 140)
	lbl_debug.visible = false
	lbl_dead = _label(40, HORIZONTAL_ALIGNMENT_CENTER, Color(0.85, 0.1, 0.1))
	lbl_dead.position = Vector2(0, 300)
	lbl_dead.size = Vector2(960, 120)
	lbl_dead.text = "VOCÊ MORREU\n[R] recomeçar"
	lbl_dead.visible = false
	text_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.03, 0.88)
	sb.border_color = Color(0.45, 0.42, 0.36)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	text_box.add_theme_stylebox_override("panel", sb)
	text_box.position = Vector2(80, 520)
	text_box.size = Vector2(800, 130)
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label = Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 22
	ls.font_color = Color(0.9, 0.88, 0.82)
	text_label.label_settings = ls
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.custom_minimum_size = Vector2(760, 90)
	text_box.add_child(text_label)
	text_box.visible = false
	add_child(text_box)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)


func _show_help(secs: float) -> void:
	lbl_help.visible = true
	lbl_help.set_meta("t", secs)


func _prompt(text: String, secs := 0.0) -> void:
	lbl_prompt.text = text
	prompt_t = secs


func _show_text(text: String, then := Callable()) -> void:
	text_open = true
	text_then = then
	text_label.text = text
	text_box.visible = true
	lbl_prompt.text = ""
	player.set_physics_process(false)
	player.idle_pose()


func _close_text() -> void:
	text_open = false
	text_box.visible = false
	player.set_physics_process(true)
	if text_then.is_valid():
		var f := text_then
		text_then = Callable()
		f.call()


## Marcador da mira: projeta o ponto mirado da câmera ativa para a tela.
func _update_hud() -> void:
	var st := "Bem"
	var col := Color(0.55, 0.85, 0.5)
	if player.hp <= player.max_hp / 3:
		st = "Grave"
		col = Color(0.95, 0.3, 0.25)
	elif player.hp <= player.max_hp * 2 / 3:
		st = "Ferida"
		col = Color(0.95, 0.8, 0.3)
	lbl_status.text = "%s    Balas: %d + %d%s" % [st, player.cylinder, player.reserve, "    Chave" if has_key else ""]
	lbl_status.label_settings.font_color = col
	lbl_mode.text = "Controle: %s  [T]" % ("tanque" if player.tank else "moderno")


# ---------------------------------------------------------------- salas

func _set_lights(r: Dictionary) -> void:
	# luzes = vazios luz_* do .glb com extras (cor, forca, raio, sala; holofote com alvo e cone)
	var points: Array = []
	var spot: Dictionary = {}
	piscas.clear()
	if lampiao_cfg.has("slot"):
		lampiao_cfg.erase("slot")
	for n in room_markers:
		if not (n as String).begins_with("luz_"):
			continue
		var node: Node3D = room_markers[n]
		var ex: Dictionary = node.get_meta("extras", {})
		if String(ex.get("sala", "")) not in r["luzes"]:
			continue
		var c: Array = ex.get("cor", [1, 1, 1])
		var f := float(ex.get("forca", 1.0))
		var L := {"pos": node.global_position, "cor": Vector4(c[0] * f, c[1] * f, c[2] * f, float(ex.get("raio", 3.0)))}
		if ex.has("alvo"):
			var al: Array = ex["alvo"]
			L["dir"] = (Vector3(al[0], al[1], al[2]) - node.global_position).normalized()
			L["cos"] = float(ex.get("cone_cos", 0.97))
			spot = L
		else:
			if points.size() < 3:
				if ex.get("pisca", false):
					piscas.append({"slot": points.size(), "chama": (n as String).contains("lampiao"), "t": 0.0, "k": 1.0})
				if lampiao and String(lampiao_cfg.get("luz", "")) == n:
					lampiao_cfg["slot"] = points.size()
					lampiao_cfg["offset"] = node.global_position - lampiao.global_position
			points.append(L)
	luzes_sala = points.size()
	var names := ["g_lamp", "g_lamp2", "g_lamp3"]
	lamp_colors.clear()
	for i in 3:
		if i < points.size():
			RenderingServer.global_shader_parameter_set(names[i] + "_pos", points[i]["pos"])
			RenderingServer.global_shader_parameter_set(names[i] + "_color", points[i]["cor"])
			lamp_colors.append(points[i]["cor"])
		else:
			RenderingServer.global_shader_parameter_set(names[i] + "_pos", Vector3(0, -50, 0))
			RenderingServer.global_shader_parameter_set(names[i] + "_color", Vector4(0, 0, 0, 1))
			lamp_colors.append(Vector4(0, 0, 0, 1))
	if spot.is_empty():
		RenderingServer.global_shader_parameter_set("g_spot_color", Vector4(0, 0, 0, 1))
	else:
		RenderingServer.global_shader_parameter_set("g_spot_pos", spot["pos"])
		RenderingServer.global_shader_parameter_set("g_spot_color", spot["cor"])
		var d: Vector3 = spot["dir"]
		RenderingServer.global_shader_parameter_set("g_spot_dir", Vector4(d.x, d.y, d.z, spot["cos"]))
	var amb: Color = r["ambiente"]
	RenderingServer.global_shader_parameter_set("g_ambient", Vector4(amb.r, amb.g, amb.b, 1))
	var fc: Color = r["neblina"]
	RenderingServer.global_shader_parameter_set("g_fog_color", Vector4(fc.r, fc.g, fc.b, 1))
	RenderingServer.global_shader_parameter_set("g_fog_range", r["neblina_faixa"])


func _load_room(id: String, at: Vector3, yaw: float) -> void:
	if room_node:
		if player.get_parent() == room_node:
			room_node.remove_child(player)
		room_node.queue_free()
	room_id = id
	room = Rooms.get_room(id)
	room_node = Node3D.new()
	room_node.name = id
	world.add_child(room_node)
	_build_room(room_node, room)
	room_node.add_child(player)
	if at == Vector3.INF:
		if room.has("inicio_no"):
			var sp: Node3D = room_markers[room["inicio_no"]]
			var ol: Array = (sp.get_meta("extras", {}) as Dictionary).get("olhar_para", [0, 0, 1])
			player.teleport(sp.global_position, Player.yaw_of(Vector3(ol[0], 0, ol[2])))
		else:
			player.teleport(room["inicio"], Player.yaw_of(room["inicio_olhar"]))
	else:
		player.teleport(at, yaw)
	for ed in room["inimigos"]:
		var sp: Node3D = room_markers[ed["no"]]
		var ex: Dictionary = sp.get_meta("extras", {})
		var en := Enemy.new()
		en.enemy_id = ed["id"]
		en.player = player
		en.cfg = data.get("afogado", {})
		en.killed.connect(func(eid: String): dead_enemies[eid] = true)
		room_node.add_child(en)
		en.global_position = sp.global_position
		# o modelo olha para +Z e o jogo usa -Z: yaw do jogo = yaw do .glb - 180 graus
		en.rotation.y = deg_to_rad(float(ex.get("yaw_graus", 180.0))) - PI
		en.reset_physics_interpolation()
		if dead_enemies.has(ed["id"]):
			en.set_dead_pose()
		elif ex.get("animacao", "") == "caido" and not enemy_awake:
			en.start_lying()
		else:
			en.state = "perseguir"
	_set_lights(room)
	active_cam = -1
	_update_camera(false)
	lbl_title.text = room["nome"]
	title_t = 2.5
	_room_sound()


func _collider(parent: Node3D, pos: Vector3, size: Vector3, layer := 1) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = layer
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)


func _build_room(parent: Node3D, r: Dictionary) -> void:
	var m := Ps1.load_model(Rooms.MODELO, [])
	if m.is_empty():
		push_error("sem " + Rooms.MODELO)
		return
	var inst: Node3D = m["model"]
	(m["root"] as Node3D).remove_child(inst)
	parent.add_child(inst)  # a sala fica nas coordenadas do .glb, sem girar
	room_markers.clear()
	for n in inst.get_children():
		room_markers[String(n.name)] = n
	# redes rede_0..7: pivô no gancho, balanço em seno pelo extras (nota de arte, seção 7)
	redes.clear()
	lampiao = room_markers.get("lampiao")
	lampiao_cfg = {}
	if lampiao:
		var lx: Dictionary = lampiao.get_meta("extras", {})
		lampiao_cfg = {"amp": deg_to_rad(float(lx.get("balanco_amplitude_graus", 3.0))),
			"per": maxf(float(lx.get("balanco_periodo_s", 4.2)), 0.5), "luz": String(lx.get("luz", "luz_lampiao"))}
	for n in inst.get_children():
		if String(n.name).begins_with("rede_"):
			var ex: Dictionary = n.get_meta("extras", {})
			redes.append({"no": n, "amp": deg_to_rad(float(ex.get("balanco_amplitude_graus", 1.4))),
				"per": maxf(float(ex.get("balanco_periodo_s", 5.0)), 0.5), "fase": float(ex.get("balanco_fase", 0.0)),
				"afogado": String(n.name) == "rede_2"})
	# chão (o piso do .glb não tem colisão)
	_collider(parent, Vector3(0.5, -0.1, 7.0), Vector3(12, 0.2, 18))
	for c in r["colisao"]:
		var h := float(c[4])
		_collider(parent, Vector3((c[0] + c[2]) * 0.5, h * 0.5, (c[1] + c[3]) * 0.5), Vector3(c[2] - c[0], h, c[3] - c[1]), int(c[5]))
	# chave, porta e cadeado
	key_mesh = room_markers.get("chave_camarote")
	if key_mesh:
		key_mesh.visible = not key_taken
	door_node = room_markers.get("porta_enfermaria")
	var padlock: Node3D = room_markers.get("cadeado")
	if padlock:
		padlock.visible = not door_unlocked
	if door_node:
		door_node.rotation.y = deg_to_rad(PORTA_ABERTA_GRAUS) if (r["porta_aberta"] or door_unlocked) else 0.0
	# porta (gatilho do .glb ou posição fixa)
	portas.clear()
	var pd: Dictionary = (r["porta"] as Dictionary).duplicate()
	if pd.has("no"):
		var g: Node3D = room_markers[pd["no"]]
		pd["pos"] = g.global_position
		pd["raio"] = float((g.get_meta("extras", {}) as Dictionary).get("raio", 0.8))
	pd["chegada_yaw"] = Player.yaw_of(pd["chegada_olhar"])
	portas.append(pd)
	# pontos de exame exam_* (raio nos extras)
	exames.clear()
	for id in r["exames"]:
		var e: Node3D = room_markers.get("exam_" + String(id))
		if e:
			exames.append({"id": id, "pos": e.global_position, "raio": float((e.get_meta("extras", {}) as Dictionary).get("raio", 0.9))})
	# câmeras fixas: gatilho_* (caixa_xz = [x0, z0, x1, z1]) ou uma câmera só
	cams.clear()
	if r.get("cameras_por_gatilho", false):
		for gname in ["gatilho_c1", "gatilho_c2", "gatilho_c3"]:
			var g: Node3D = room_markers[gname]
			var ex: Dictionary = g.get_meta("extras", {})
			var cx: Array = ex["caixa_xz"]
			cams.append({"cam": room_markers[ex["camera"]], "zona": Rect2(cx[0], cx[1], cx[2] - cx[0], cx[3] - cx[1])})
	elif r.has("cameras_mais_longe"):
		# sala pequena: vale a câmera mais longe da protagonista (com folga para não ficar trocando)
		for cname in r["cameras_mais_longe"]:
			cams.append({"cam": _camera_extra(inst, cname), "zona": Rect2(-100, -100, 200, 200), "mais_longe": true})
	else:
		cams.append({"cam": room_markers[r["camera_fixa"]], "zona": Rect2(-100, -100, 200, 200)})
	_ajustar_cameras()


## Câmera que não está no .glb (criada pelos dados, em "cameras").
func _camera_extra(inst: Node3D, cname: String) -> Camera3D:
	if room_markers.has(cname):
		return room_markers[cname]
	var c := Camera3D.new()
	c.name = cname
	c.near = 0.05
	c.far = 30.0
	inst.add_child(c)
	room_markers[cname] = c
	return c


## Enquadramento por dados (prova.json, "cameras"): posição, ponto para onde
## olha e campo de visão vertical. Substitui o do .glb sem editar o arquivo.
func _ajustar_cameras() -> void:
	var cfg: Dictionary = data.get("cameras", {})
	for c in cams:
		var cam: Camera3D = c["cam"]
		var k := String(cam.name)
		if not cfg.has(k):
			continue
		var cc: Dictionary = cfg[k]
		var pos := _v3(cc["posicao"])
		var alvo := _v3(cc["olhar_para"])
		var tr := Transform3D(Basis.looking_at(alvo - pos, Vector3.UP), pos)
		if cam.is_inside_tree():
			cam.global_transform = tr
		else:
			cam.transform = tr
		cam.fov = float(cc.get("fov_graus", cam.fov))


## Para os testes de câmera: distância da lente (no chão e até o peito) e se
## a cabeça e os pés da protagonista caem dentro do quadro.
func _enquadramento() -> Dictionary:
	var cam := svp.get_camera_3d()
	if cam == null or player == null:
		return {}
	var p := player.global_position
	var cp := cam.global_position
	var sz := Vector2(svp.size)
	var r := {"cam_dist": snappedf(Vector2(p.x - cp.x, p.z - cp.z).length(), 0.01),
		"cam_dist_peito": snappedf(cp.distance_to(p + Vector3(0, 1.0, 0)), 0.01)}
	for k in [["cabeca_no_quadro", 1.75], ["pes_no_quadro", 0.0]]:
		var w: Vector3 = p + Vector3(0, k[1], 0)
		var sp := cam.unproject_position(w)
		r[k[0]] = not cam.is_position_behind(w) and sp.x >= 0 and sp.y >= 0 and sp.x <= sz.x and sp.y <= sz.y
	return r


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _update_camera(keep_dir := true) -> void:
	var p := Vector2(player.global_position.x, player.global_position.z)
	var idx := active_cam
	if cams.size() > 1 and cams[0].get("mais_longe", false):
		var best := -1.0
		for i in cams.size():
			var cp: Vector3 = (cams[i]["cam"] as Camera3D).global_position
			var d := p.distance_to(Vector2(cp.x, cp.z)) + (0.15 if i == active_cam else 0.0)
			if d > best:
				best = d
				idx = i
	else:
		for i in cams.size():
			var z: Rect2 = cams[i]["zona"]
			if z.has_point(p):
				idx = i
				break
	if idx == -1:
		idx = 0
	if idx != active_cam:
		active_cam = idx
		t_corte = t_game
		var cam: Camera3D = cams[idx]["cam"]
		cam.current = true
		var f := -cam.global_basis.z
		player.on_camera_cut(Player.yaw_of(f), keep_dir)


## Modo nítido (opção para o Daniel comparar, desligado por padrão): imagem
## 480x360, tremor de vértice pela metade e sombra suave sob os personagens.
func _set_nitido(on: bool) -> void:
	Ps1.nitido = on
	svp.size = Vector2i(480, 360) if on else RENDER_SIZE
	RenderingServer.global_shader_parameter_set("g_snap_res", Vector2(640, 480) if on else Vector2(RENDER_SIZE))
	for n in get_tree().get_nodes_in_group("sombra_dura"):
		n.visible = not on
	for n in get_tree().get_nodes_in_group("sombra_suave"):
		n.visible = on


func _wake_enemy() -> void:
	if enemy_awake:
		return
	enemy_awake = true
	# o rádio corta (mesmo player toca o clique de desligar) e entra o estinger; não religa
	som.loop(radio_player, "radio_desligar")
	som.loop(rede_player, "", 0.5)
	som.one("estinger_afogado_levanta")
	for e in get_tree().get_nodes_in_group("inimigo"):
		e.wake()


func _examine(ex: Dictionary) -> void:
	var id: String = ex["id"]
	if id == "mala":
		if key_taken:
			som.one("enf_examinar", player)
			_show_text(_txt("mala_vazia"))
			return
		som.one("obj_mala_abre", player)
		get_tree().create_timer(0.35).timeout.connect(func(): som.one("enf_pegar_item", player))
		key_taken = true
		has_key = true
		if key_mesh:
			key_mesh.visible = false
		var extra: int = int(data.get("mala_balas", 2))
		player.add_reserve(extra)
		var msg := _txt("mala")
		if extra > 0:
			msg += "\n" + _txt("mala_balas")
		# pegar a chave levanta o afogado (quando a caixa de texto fecha)
		_show_text(msg, _wake_enemy)
		return
	som.one("enf_examinar", player)
	_show_text(_txt(id))


func _use_door(d: Dictionary) -> void:
	if d.get("trancada", false) and not door_unlocked:
		if not has_key:
			som.one("obj_porta_trancada", door_node if door_node else player)
			_show_text(_txt("porta_trancada"))
			return
		door_unlocked = true
		_show_text(_txt("porta_abre"), func(): _open_door_then(d))
		return
	_go_through(d)


## Destranca: o cadeado some e a porta gira até encostar na parede de dentro da enfermaria.
func _open_door_then(d: Dictionary) -> void:
	var padlock: Node3D = room_markers.get("cadeado")
	if padlock:
		padlock.visible = false
	if door_node:
		som.one("obj_cadeado_cai", door_node)
		get_tree().create_timer(0.3).timeout.connect(func(): som.one("obj_porta_abre", door_node))
		transitioning = true
		player.set_physics_process(false)
		player.idle_pose()
		var tw := create_tween()
		tw.tween_property(door_node, "rotation:y", deg_to_rad(PORTA_ABERTA_GRAUS), 0.7).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func(): _go_through(d))
	else:
		_go_through(d)


func _go_through(d: Dictionary) -> void:
	transitioning = true
	player.set_physics_process(false)
	player.idle_pose()
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.35)
	tw.tween_interval(0.5)
	tw.tween_callback(func():
		_load_room(d["destino"], d["chegada"], d["chegada_yaw"]))
	tw.tween_property(fade, "color:a", 0.0, 0.4)
	tw.tween_callback(func():
		player.set_physics_process(true)
		transitioning = false)


func _on_player_hurt(_hp: int) -> void:
	red.color.a = 0.45


func _on_player_died() -> void:
	lbl_dead.visible = true
	som.one("enf_morte", player)
	som.duck(-6.0, 2.0, true)


# ---------------------------------------------------------------- som

func _ligar_som() -> void:
	som.start()
	_room_sound()


## Ambiente 2D nas duas salas; no convés, o bolero no rádio (3D) e a rede do
## afogado rangendo enquanto ele está caído.
func _room_sound() -> void:
	if som == null:
		return
	som.loop(som.amb, "amb_salao_redes_loop")
	radio_player = null
	rede_player = null
	if room_id != "sala1" or room_node == null:
		return
	var rn: Node3D = room_markers.get("radio", room_markers.get("exam_radio"))
	if rn:
		radio_player = room_node.get_node_or_null("RadioSom")
		if radio_player == null:
			radio_player = AudioStreamPlayer3D.new()
			radio_player.name = "RadioSom"
			radio_player.unit_size = 1.5
			radio_player.max_distance = 13.0
			radio_player.attenuation_filter_cutoff_hz = 20500.0
			room_node.add_child(radio_player)
			radio_player.global_position = rn.global_position + Vector3(0, 0.15 if rn.name == "radio" else 0.0, 0)
		if not enemy_awake:
			som.loop(radio_player, "radio_bolero_loop_mono")
	var rd: Node3D = room_markers.get("rede_2")
	if rd:
		rede_player = room_node.get_node_or_null("RedeSom")
		if rede_player == null:
			rede_player = AudioStreamPlayer3D.new()
			rede_player.name = "RedeSom"
			rede_player.unit_size = 1.5
			rede_player.max_distance = 9.0
			room_node.add_child(rede_player)
			rede_player.global_position = rd.global_position + Vector3(0, -0.6, 0)
		if not enemy_awake:
			som.loop(rede_player, "amb_rede_rangendo_loop")


# ---------------------------------------------------------------- laço

func _process(delta: float) -> void:
	t_game += delta
	fps_frames += 1
	fps_time += delta
	frame_ms_max_win = maxf(frame_ms_max_win, delta * 1000.0)
	if fps_time >= 1.0:
		fps_now = fps_frames / fps_time
		if Time.get_ticks_msec() > 5000:
			fps_min = minf(fps_min, fps_now)
			frame_ms_max = maxf(frame_ms_max, frame_ms_max_win)
		fps_baldes.append([fps_frames, fps_time, frame_ms_max_win])
		if fps_baldes.size() > FPS_JANELA_S:
			fps_baldes.pop_front()
		var nq := 0
		var ns := 0.0
		fps_min_janela = 9999.0
		pior_ms_janela = 0.0
		for bk in fps_baldes:
			nq += int(bk[0])
			ns += float(bk[1])
			fps_min_janela = minf(fps_min_janela, float(bk[0]) / float(bk[1]))
			pior_ms_janela = maxf(pior_ms_janela, float(bk[2]))
		fps_media = nq / ns
		fps_frames = 0
		fps_time = 0.0
		frame_ms_max_win = 0.0
		lbl_fps.text = "%.0f FPS agora\nmédia %ds: %.1f   mín %ds: %.0f\npior quadro %ds: %.1f ms" % [fps_now, fps_baldes.size(), fps_media, fps_baldes.size(), fps_min_janela, fps_baldes.size(), pior_ms_janela]
	if Input.is_action_just_pressed("mostrar_fps"):
		show_fps = not show_fps
		lbl_fps.visible = show_fps
	if Input.is_action_just_pressed("efeito_ps1"):
		var on: float = RenderingServer.global_shader_parameter_get("g_ps1")
		RenderingServer.global_shader_parameter_set("g_ps1", 0.0 if on > 0.5 else 1.0)
		_prompt("Efeito PS1: " + ("desligado" if on > 0.5 else "ligado"), 1.5)
	if Input.is_action_just_pressed("ajuda"):
		if lbl_help.visible:
			lbl_help.visible = false
		else:
			_show_help(30.0)
	if lbl_help.visible:
		var ht: float = lbl_help.get_meta("t") - delta
		lbl_help.set_meta("t", ht)
		if ht <= 0:
			lbl_help.visible = false
	title_t -= delta
	lbl_title.visible = title_t > 0
	red.color.a = maxf(red.color.a - delta * 1.2, 0.0)
	# ouvido na cabeça da enfermeira, orientado pela câmera ativa (esquerda/direita da tela)
	if player and is_instance_valid(player) and player.is_inside_tree():
		var vc := svp.get_camera_3d()
		ouvido.global_transform = Transform3D(vc.global_basis if vc else Basis(), player.global_position + Vector3(0, 1.5, 0))
	# redes: ang = amplitude * sin(2 pi (t / período + fase)); a do afogado acalma depois que ele levanta
	var calm := float((data.get("redes_balanco", {}) as Dictionary).get("rede_vazia_multiplicador", 0.35))
	for r in redes:
		var k: float = calm if (r["afogado"] and enemy_awake) else 1.0
		r["k"] = move_toward(float(r.get("k", 1.0)), k, delta * 0.15)
		(r["no"] as Node3D).rotation.z = float(r["amp"]) * float(r["k"]) * sin(TAU * (t_game / float(r["per"]) + float(r["fase"])))
	# lampião: pêndulo em x e z (elipse, fase de 1/4 entre os eixos); a luz vai junto
	if lampiao and is_instance_valid(lampiao) and not lampiao_cfg.is_empty():
		var a := TAU * t_game / float(lampiao_cfg["per"])
		lampiao.rotation = Vector3(float(lampiao_cfg["amp"]) * sin(a), 0.0, float(lampiao_cfg["amp"]) * 0.6 * cos(a))
		if lampiao_cfg.has("slot"):
			var lp: Vector3 = lampiao.global_position + lampiao.global_basis * (lampiao_cfg["offset"] as Vector3)
			RenderingServer.global_shader_parameter_set(["g_lamp", "g_lamp2", "g_lamp3"][int(lampiao_cfg["slot"])] + "_pos", lp)
	# luzes que piscam (extras pisca: true): tubo apaga de vez em quando, chama do lampião tremula
	for pz in piscas:
		pz["t"] = float(pz["t"]) - delta
		if float(pz["t"]) <= 0.0:
			var k := 1.0
			if pz["chama"]:
				pz["t"] = randf_range(0.06, 0.16)
				k = randf_range(0.82, 1.05)
			else:
				var off := randf() < 0.25
				pz["t"] = randf_range(0.04, 0.12) if off else randf_range(0.3, 2.5)
				k = 0.25 if off else 1.0
			pz["k"] = k
			var c: Vector4 = lamp_colors[int(pz["slot"])]
			RenderingServer.global_shader_parameter_set(["g_lamp", "g_lamp2", "g_lamp3"][int(pz["slot"])] + "_color", Vector4(c.x * k, c.y * k, c.z * k, c.w))
	if Input.is_action_just_pressed("nitido"):
		_set_nitido(not Ps1.nitido)
		_prompt("Imagem nítida: " + ("ligada" if Ps1.nitido else "desligada"), 1.5)
	if Input.is_action_just_pressed("modo_teste"):
		show_debug = not show_debug
		lbl_debug.visible = show_debug
	if show_debug:
		lbl_debug.text = _debug_text()
	if Input.is_action_just_pressed("recomecar") and not transitioning:
		_start_game()
		return
	if player.dead:
		_update_hud()
		_js_bridge(delta)
		return
	if Input.is_action_just_pressed("trocar_controle"):
		player.tank = not player.tank
		_prompt("Controle " + ("tanque" if player.tank else "moderno"), 1.5)
	RenderingServer.global_shader_parameter_set("g_player_pos", player.global_position)
	RenderingServer.global_shader_parameter_set("g_flash", player.flash)
	if text_open:
		if Input.is_action_just_pressed("acao"):
			_close_text()
	elif not transitioning:
		_update_camera()
		var en0 := _enemy()
		if en0 and active_cam >= 0:
			en0.lente = (cams[active_cam]["cam"] as Camera3D).global_position
			if en0.state not in ["caido", "morto", "levantar"]:
				if t_game - t_corte > 1.5:
					afogado_lente_min = minf(afogado_lente_min, en0.dist_lente())
				else:
					afogado_lente_min_corte = minf(afogado_lente_min_corte, en0.dist_lente())
		if room_id == "sala1" and not enemy_awake and player.global_position.z > linha_do_meio_z:
			_wake_enemy()
		near_door = {}
		near_exam = {}
		if not player.grabbed and not player.aiming:
			var best := 99.0
			for d in portas:
				var to_d: Vector3 = (d["pos"] as Vector3) - player.global_position
				to_d.y = 0
				if to_d.length() < float(d["raio"]) + 0.3 and (to_d.length() < 0.4 or player.facing().angle_to(to_d) < deg_to_rad(70)):
					near_door = d
			for ex in exames:
				var to_e: Vector3 = (ex["pos"] as Vector3) - player.global_position
				to_e.y = 0
				var dist := to_e.length()
				if dist < float(ex["raio"]) and dist < best and (dist < 0.4 or player.facing().angle_to(to_e) < deg_to_rad(80)):
					best = dist
					near_exam = ex
		if not near_door.is_empty():
			if prompt_t <= 0:
				lbl_prompt.text = "[E] abrir a porta"
			if Input.is_action_just_pressed("acao"):
				_use_door(near_door)
		elif not near_exam.is_empty():
			if prompt_t <= 0:
				lbl_prompt.text = "[E] pegar" if near_exam["id"] == "mala" and not key_taken else "[E] examinar"
			if Input.is_action_just_pressed("acao"):
				_examine(near_exam)
		elif prompt_t <= 0:
			lbl_prompt.text = ""
	prompt_t -= delta
	_update_hud()
	_js_bridge(delta)


func _enemy() -> Enemy:
	for e in get_tree().get_nodes_in_group("inimigo"):
		if not e.is_queued_for_deletion():
			return e
	return null


## O afogado está no quadro da câmera ativa e em cima do chão?
func _enemy_on_screen(e: Enemy) -> bool:
	if e == null or active_cam < 0:
		return false
	var cam: Camera3D = cams[active_cam]["cam"]
	var p := e.global_position + Vector3(0, 0.3, 0)
	return absf(e.global_position.y) < 0.3 and cam.is_position_in_frustum(p) and cam.global_position.distance_to(p) < 13.0


func _anim_info(ap: AnimationPlayer) -> String:
	if ap == null:
		return "-"
	if ap.current_animation == "":
		return "%s (parada no fim)" % ap.assigned_animation
	return "%s %.2f/%.2f s x%.2f" % [ap.current_animation, ap.current_animation_position, ap.current_animation_length, ap.speed_scale]


func _debug_text() -> String:
	var e := _enemy()
	var lines := ["MODO DE TESTE  [F4]   sala %s  câmera %s" % [room_id, ["C1", "C2", "C3", "-"][clampi(active_cam, 0, 3)] if room_id == "sala1" else "enfermaria %d" % (active_cam + 1)]]
	var pst := "morta" if player.dead else ("agarrada" if player.grabbed else ("mirando" if player.aiming else "livre"))
	lines.append("Enfermeira: %s  vida %d  anim %s" % [pst, player.hp, _anim_info(player.anim)])
	if e:
		var ep := e.global_position
		lines.append("Afogado: %s  vida %d  anim %s" % [e.state, e.hp, _anim_info(e.anim)])
		lines.append("  posição %.2f, %.2f, %.2f   na tela: %s" % [ep.x, ep.y, ep.z, "sim" if _enemy_on_screen(e) else "não"])
		var d := ep - player.global_position
		d.y = 0
		lines.append("Distância: %.2f m   linha que levanta: z > %.1f" % [d.length(), linha_do_meio_z])
	else:
		lines.append("Afogado: nesta sala não há")
	lines.append("%.0f FPS  média 5 s %.1f  mín 5 s %.0f  pior quadro %.0f ms" % [fps_now, fps_media, fps_min_janela, frame_ms_max])
	return "\n".join(lines)


## Ponte para testes no navegador: lê window.gaiolaCmd e publica window.gaiolaState.
func _js_bridge(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	js_t += delta
	if js_t < 0.25:
		return
	js_t = 0.0
	var cmd: Variant = JavaScriptBridge.eval("(function(){var c=window.gaiolaCmd||'';window.gaiolaCmd='';return c;})()", true)
	if cmd is String and cmd != "":
		for part in (cmd as String).split(";"):
			var kv := part.split(":")
			match kv[0]:
				"tp":
					var n := kv[1].split(",")
					player.teleport(Vector3(float(n[0]), 0, float(n[1])), float(n[2]))
				"modo":
					player.tank = kv[1] == "tanque"
				"sala":
					_load_room(kv[1], Vector3.INF, 0.0)
					active_cam = -1
					_update_camera(false)
				"ajuda":
					lbl_help.visible = kv[1] == "1"
					lbl_help.set_meta("t", 999.0)
				"fps":
					show_fps = kv[1] == "1"
					lbl_fps.visible = show_fps
				"ps1":
					RenderingServer.global_shader_parameter_set("g_ps1", float(kv[1]))
				"linha":
					linha_do_meio_z = float(kv[1])
				"nitido":
					_set_nitido(kv[1] == "1")
				"teste":
					show_debug = kv[1] == "1"
					lbl_debug.visible = show_debug
				"titulo":
					title_t = 0.0
				"vida":
					player.hp = int(kv[1])
				"recomecar":
					_start_game()
				"congelar":
					for e in get_tree().get_nodes_in_group("inimigo"):
						e.set_physics_process(kv[1] != "1")
				"inimigo":
					var n3 := kv[1].split(",")
					for e in get_tree().get_nodes_in_group("inimigo"):
						if e.is_targetable():
							e.global_position = Vector3(float(n3[0]), 0, float(n3[1]))
							e.rotation.y = float(n3[2])
							e.reset_physics_interpolation()
							e.cd = 2.0
	var en_hp := -1
	var en_state := ""
	var en_pos := Vector3.ZERO
	var en_model := false
	var en_anim := ""
	var en_vis := false
	var e0 := _enemy()
	if e0:
		en_hp = e0.hp
		en_state = e0.state
		en_pos = e0.global_position
		en_model = e0.uses_model()
		en_anim = e0.anim_name()
		en_vis = _enemy_on_screen(e0)
	var p := player.global_position
	var st := {
		"sala": room_id, "cam": active_cam, "x": snappedf(p.x, 0.01), "z": snappedf(p.z, 0.01),
		"yaw": snappedf(player.rotation.y, 0.01), "hp": player.hp, "tambor": player.cylinder, "reserva": player.reserve,
		"mirando": player.aiming, "mira": player.aim_level, "alvo_travado": player.aim_target != null, "mira_pitch": snappedf(player.aim_pitch, 0.01), "parte": player.aim_part(), "mira_pose": ([player.blend.shown, snappedf(player.blend.u, 0.01), snappedf(player.blend.weight, 0.01), player.anim.current_animation, snappedf(player.anim.current_animation_position, 0.01), player.anim.is_playing()] if player.blend else []), "mao": [snappedf(player.hand_local().x, 0.0001), snappedf(player.hand_local().y, 0.0001), snappedf(player.hand_local().z, 0.0001)], "tanque": player.tank, "morta": player.dead, "agarrada": player.grabbed,
		"chave": has_key, "afogado_acordado": enemy_awake, "texto": text_label.text if text_open else "",
		"exame_perto": near_exam.get("id", ""), "porta_perto": not near_door.is_empty(),
		"inimigo_hp": en_hp, "inimigo_estado": en_state, "inimigo_x": snappedf(en_pos.x, 0.01), "inimigo_z": snappedf(en_pos.z, 0.01),
		"inimigo_y": snappedf(en_pos.y, 0.01), "inimigo_anim": en_anim, "inimigo_na_tela": en_vis, "enfermeira_anim": player.anim_name(),
		"afogado_glb": en_model, "enfermeira_glb": player.anim != null,
		"fps": snappedf(fps_now, 0.1), "fps_min": snappedf(fps_min, 0.1), "fps_media_5s": snappedf(fps_media, 0.1), "fps_min_5s": snappedf(fps_min_janela, 0.1), "pior_ms_5s": snappedf(pior_ms_janela, 0.1), "pior_ms": snappedf(frame_ms_max, 0.1),
		"transicao": transitioning, "nitido": Ps1.nitido, "resolucao": [svp.size.x, svp.size.y],
		"som": som.on, "radio": som.tocando(radio_player), "ambiente": som.tocando(som.amb), "sons": som.historico.slice(-12),
		"som_ouvido": ouvido.is_current(),
	}
	st.merge(_enquadramento())
	if e0:
		st["inimigo_yaw"] = snappedf(e0.rotation.y, 0.01)
		st["inimigo_dist_lente"] = snappedf(e0.dist_lente(), 0.01)
		st["afogado_lente_min"] = snappedf(afogado_lente_min, 0.01)
		st["afogado_lente_min_corte"] = snappedf(afogado_lente_min_corte, 0.01)
		st["afogado_boca_graus"] = snappedf(e0.boca_graus(), 0.1)
		st["agarrao_fase_dif"] = snappedf(e0.fase_agarrao(), 0.001)
		var sks := e0.find_children("*", "Skeleton3D", true, false)
		if not sks.is_empty():
			var sk: Skeleton3D = sks[0]
			var hb := sk.find_bone("mao.R")
			if hb >= 0:
				var hw := sk.global_transform * sk.get_bone_global_pose(hb).origin
				var rel := hw - e0.global_position
				st["afogado_mao"] = [snappedf(rel.x, 0.01), snappedf(hw.y, 0.01), snappedf(rel.z, 0.01), snappedf(Vector2(hw.x - p.x, hw.z - p.z).length(), 0.01)]
	st["cano_pitch"] = snappedf(player.gun_pitch(), 0.1)
	st["luzes_pontuais"] = luzes_sala
	st["luzes_pisca"] = piscas.size()
	st["lampiao_luz"] = lampiao_cfg.has("slot")
	st["redes_graus"] = redes.map(func(r): return snappedf(rad_to_deg((r["no"] as Node3D).rotation.z), 0.01))
	JavaScriptBridge.eval("window.gaiolaState=" + JSON.stringify(st) + ";", true)
