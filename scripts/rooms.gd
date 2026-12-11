## Dados das salas (spec do Game Designer v0.1). A geometria ainda é provisória:
## quando chegar sala_conves_enfermaria.glb, a sala troca e estes dados ficam
## para câmeras, colisão e examináveis.
## Coordenadas em metros; a sala fica centrada na origem. +X = fundo do convés.
## zona das câmeras: Rect2(x, z, largura, profundidade) no chão.
class_name Rooms
extends RefCounted


static func get_room(id: String) -> Dictionary:
	match id:
		"sala1":
			return {
				"nome": "Salão das redes",
				"tamanho": Vector3(12, 2.35, 7),
				"piso": "madeira", "parede": "metal", "teto": "madeira",
				"lampada": Vector3(-3.0, 2.0, 0.0), "cor_lampada": Color(1.0, 0.75, 0.45), "raio_lampada": 4.2,
				"lampada2": Vector3(3.2, 2.0, 0.2), "cor_lampada2": Color(0.75, 0.85, 0.7), "raio_lampada2": 3.6,
				"ambiente": Color(0.1, 0.11, 0.115),
				"neblina": Color(0.02, 0.035, 0.035), "neblina_faixa": Vector2(3.5, 13.0),
				# 3 fileiras de redes, cada uma com redes dos dois lados do corredor central
				"fileiras_redes": [
					{"x0": -3.6, "x1": -1.6, "vultos": [1, 4]},
					{"x0": -0.5, "x1": 1.5, "vultos": [2]},
					{"x0": 2.6, "x1": 3.8, "vultos": [3]},
				],
				"blocos": [
					{"pos": Vector3(4.4, 0.38, -3.2), "tam": Vector3(0.8, 0.76, 0.5), "tex": "madeira"},  # mesa do rádio
					{"pos": Vector3(-4.6, 0.3, -3.1), "tam": Vector3(0.9, 0.6, 0.6), "tex": "caixa"},
					{"pos": Vector3(-5.4, 0.25, 3.15), "tam": Vector3(0.7, 0.5, 0.5), "tex": "caixa"},
				],
				"enfeites": [
					{"pos": Vector3(4.4, 0.88, -3.25), "tam": Vector3(0.36, 0.24, 0.2), "tex": "metal_escuro"},  # rádio
					{"pos": Vector3(4.5, 0.9, -3.14), "tam": Vector3(0.1, 0.06, 0.01), "tex": "liso", "cor": Color(1.0, 0.7, 0.3), "emissivo": 1.0},
					{"pos": Vector3(2.05, 1.35, -3.47), "tam": Vector3(0.9, 0.65, 0.04), "tex": "quadro"},  # quadro de paradas
					{"pos": Vector3(-1.0, 0.12, 2.95), "tam": Vector3(0.7, 0.24, 0.45), "tex": "mala"},  # mala
					{"pos": Vector3(-1.0, 0.36, 3.2), "tam": Vector3(0.7, 0.45, 0.05), "tex": "mala"},  # tampa aberta
					{"pos": Vector3(5.0, 0.01, 2.5), "tam": Vector3(0.9, 0.02, 0.9), "tex": "metal_escuro"},  # escotilha
				],
				"lodo": [
					Vector3(4.6, 0, 2.1), Vector3(4.0, 0, 1.5), Vector3(3.3, 0, 0.9), Vector3(2.6, 0, 0.3),
					Vector3(2.0, 0, -0.3), Vector3(1.4, 0, -0.9), Vector3(1.0, 0, -1.5),
				],
				"chave": Vector3(-1.0, 0.27, 2.9),
				"cameras": [
					# C1 entrada: alta, de canto, mostra a sala inteira e a distância até a porta
					{"pos": Vector3(-5.8, 2.15, -3.3), "alvo": Vector3(0.0, 0.0, 1.4), "fov": 55.0, "zona": Rect2(-6.0, -3.5, 4.5, 7.0)},
					# C2 meio: baixa, entre as redes
					{"pos": Vector3(2.05, 0.55, 3.3), "alvo": Vector3(-0.2, 0.6, -2.0), "fov": 55.0, "zona": Rect2(-1.5, -3.5, 3.6, 7.0)},
					# C3 fundo: olha de volta para a entrada, perto da porta e do rádio
					{"pos": Vector3(5.8, 2.1, 3.25), "alvo": Vector3(-0.3, 0.2, -2.8), "fov": 55.0, "zona": Rect2(2.1, -3.5, 3.9, 7.0)},
				],
				"portas": [
					{"id": "camarotes", "pos": Vector3(5.35, 0, -3.5), "yaw": PI, "destino": "sala2", "trancada": true,
						"chegada": Vector3(-2.8, 0, 0), "chegada_yaw": -PI * 0.5},
				],
				"examinaveis": [
					{"id": "redes", "pos": Vector3(-2.6, 0, 0.8), "raio": 1.1},
					{"id": "redes", "pos": Vector3(0.5, 0, -0.8), "raio": 1.1},
					{"id": "mala", "pos": Vector3(-1.0, 0, 2.95), "raio": 1.0},
					{"id": "trilha", "pos": Vector3(2.9, 0, 0.6), "raio": 0.9},
					{"id": "radio", "pos": Vector3(4.4, 0, -3.2), "raio": 1.1},
					{"id": "quadro", "pos": Vector3(2.05, 0, -3.5), "raio": 1.2},
				],
				"inimigos": [
					{"id": "afogado1", "pos": Vector3(0.6, 0, -2.3), "yaw": PI, "comeca": "caido"},
				],
				"inicio": Vector3(-4.4, 0, 0.4), "inicio_yaw": -PI * 0.5,
			}
		"sala2":
			return {
				"nome": "Corredor dos camarotes (vazio)",
				"tamanho": Vector3(7, 2.3, 4),
				"piso": "madeira", "parede": "metal", "teto": "metal_escuro",
				"lampada": Vector3(0.5, 2.0, 0.0), "cor_lampada": Color(0.6, 0.75, 0.85), "raio_lampada": 2.8,
				"lampada2": Vector3(0, -50, 0), "cor_lampada2": Color(0, 0, 0), "raio_lampada2": 1.0,
				"ambiente": Color(0.07, 0.08, 0.085),
				"neblina": Color(0.01, 0.02, 0.03), "neblina_faixa": Vector2(3.0, 11.0),
				"fileiras_redes": [], "blocos": [], "lodo": [],
				"enfeites": [
					{"pos": Vector3(1.0, 1.05, -2.0), "tam": Vector3(0.9, 2.1, 0.06), "tex": "porta"},
					{"pos": Vector3(-1.2, 1.05, 2.0), "tam": Vector3(0.9, 2.1, 0.06), "tex": "porta"},
					{"pos": Vector3(2.6, 1.05, -2.0), "tam": Vector3(0.9, 2.1, 0.06), "tex": "porta"},
				],
				"cameras": [
					{"pos": Vector3(3.2, 2.0, 1.7), "alvo": Vector3(-2.0, 0.5, -0.8), "fov": 55.0, "zona": Rect2(-3.5, -2.0, 7.0, 4.0)},
				],
				"portas": [
					{"id": "salao", "pos": Vector3(-3.5, 0, 0.0), "yaw": -PI * 0.5, "destino": "sala1", "trancada": false,
						"chegada": Vector3(5.35, 0, -2.7), "chegada_yaw": PI},
				],
				"examinaveis": [],
				"inimigos": [],
				"inicio": Vector3(-2.8, 0, 0), "inicio_yaw": -PI * 0.5,
			}
	return {}
