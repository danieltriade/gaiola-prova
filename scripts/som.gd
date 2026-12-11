## Som da sala de prova: lê audio/manifest.json do Diretor de Áudio (volume
## sugerido e loop de cada arquivo) e toca por nome. Efeitos curtos ganham um
## player próprio que some no fim; loops ficam em players fixos.
## O navegador só libera áudio depois do primeiro clique ou tecla: até start(),
## nada toca.
class_name Som
extends Node

const DIR := "res://audio/"
const MAX_VOZES := 16
const BAIXA_PRIORIDADE := ["amb_rede_rangendo_loop", "afo_pingar_loop", "afo_raizes_estalo"]

static var inst: Som
var on := false
var vol := {}
var loops := {}
var cache := {}
var last := {}
var vozes := 0
var historico: Array[String] = []  # últimos sons tocados (para os testes)
var amb: AudioStreamPlayer
var amb_duck := 0.0


func _ready() -> void:
	_buses()
	var f := FileAccess.open(DIR + "manifest.json", FileAccess.READ)
	if f:
		var m: Variant = JSON.parse_string(f.get_as_text())
		if m is Dictionary:
			for a in (m as Dictionary).get("arquivos", []):
				var n := String(a["arquivo"]).get_basename()
				vol[n] = float(a.get("volume_db_sugerido", 0.0))
				loops[n] = bool(a.get("loop", false))
	amb = AudioStreamPlayer.new()
	amb.bus = "Ambiente"
	add_child(amb)


func _buses() -> void:
	for b in ["Ambiente", "Radio", "SFX", "Musica"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		AudioServer.add_bus_effect(0, lim)


func start() -> void:
	on = true


func stream(n: String) -> AudioStream:
	if not cache.has(n):
		var s: AudioStream = load(DIR + n + ".ogg") if ResourceLoader.exists(DIR + n + ".ogg") else null
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = bool(loops.get(n, false))
		cache[n] = s
	return cache[n]


## Sorteia base_01..base_NN sem repetir o último.
func pick(base: String, count: int) -> String:
	var k := randi_range(1, count)
	if count > 1 and last.get(base, 0) == k:
		k = k % count + 1
	last[base] = k
	return "%s_%02d" % [base, k]


func bus_of(n: String) -> String:
	if n.begins_with("amb_"):
		return "Ambiente"
	if n.begins_with("radio_"):
		return "Radio"
	if n.begins_with("estinger"):
		return "Musica"
	return "SFX"


func _log(n: String) -> void:
	historico.append(n)
	if historico.size() > 30:
		historico.pop_front()


## Efeito curto. at = nó onde o som fica (3D); null = sem posição.
func one(n: String, at: Node3D = null, unit := 2.0, maxd := 15.0, pitch_lo := 1.0, pitch_hi := 1.0) -> void:
	if not on or stream(n) == null:
		return
	if vozes >= MAX_VOZES:
		for b in BAIXA_PRIORIDADE:
			if n.begins_with(b):
				return
	var p: Node
	if at:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = unit
		p3.max_distance = maxd
		p3.attenuation_filter_cutoff_hz = 20500.0
		p3.stream = stream(n)
		p3.volume_db = vol.get(n, 0.0)
		p3.pitch_scale = randf_range(pitch_lo, pitch_hi)
		p3.bus = bus_of(n)
		at.add_child(p3)
		p3.play()
		p = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.stream = stream(n)
		p2.volume_db = vol.get(n, 0.0)
		p2.pitch_scale = randf_range(pitch_lo, pitch_hi)
		p2.bus = bus_of(n)
		add_child(p2)
		p2.play()
		p = p2
	vozes += 1
	_log(n)
	p.finished.connect(p.queue_free)
	p.tree_exiting.connect(func(): vozes -= 1)


## Loop num player fixo (2D ou 3D). n = "" para parar (fade em segundos).
func loop(p: Node, n: String, fade := 0.0) -> void:
	if p == null:
		return
	var cur := String(p.get_meta("som", ""))
	if not on:
		n = ""
	if cur == n:
		return
	p.set_meta("som", n)
	if n == "" or stream(n) == null:
		if fade > 0.0 and p.get("playing"):
			var tw := p.create_tween()
			tw.tween_property(p, "volume_db", -60.0, fade)
			tw.tween_callback(p.stop)
		else:
			p.stop()
		return
	p.set("stream", stream(n))
	p.set("volume_db", vol.get(n, 0.0))
	p.set("bus", bus_of(n))
	p.call("play")
	_log(n)


func tocando(p: Node) -> String:
	return String(p.get_meta("som", "")) if p and p.get("playing") else ""


## Abaixa o bus Ambiente por um tempo (tiro: -3 dB por 1 s; morte: -6 dB em 2 s, fica).
func duck(db: float, secs: float, permanente := false) -> void:
	var i := AudioServer.get_bus_index("Ambiente")
	var tw := create_tween()
	tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(i, v), AudioServer.get_bus_volume_db(i), db, 0.1 if not permanente else secs)
	if not permanente:
		tw.tween_interval(secs)
		tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(i, v), db, 0.0, 0.4)


func reset() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambiente"), 0.0)
