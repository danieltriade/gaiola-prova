## Dados das salas. A geometria, as câmeras, os gatilhos de câmera, os pontos
## de exame, as luzes e os pontos de nascimento vêm de sala_conves_enfermaria.glb
## (nós nomeados pelo Diretor de Arte). Aqui ficam só o que o .glb não traz:
## colisão em caixas simples, porta, nome e ambiente.
## Coordenadas do .glb, em metros: convés de x -3 a 3 e z 0 a 11 (fundo = porta
## da enfermaria); enfermaria de x -0,6 a 3 e z 11 a 14,2.
## colisao: [x0, z0, x1, z1, altura, camada]; camada 8 = só a protagonista
## (o afogado atravessa as redes).
class_name Rooms
extends RefCounted

const MODELO := "res://arte/sala_conves_enfermaria.glb"


static func get_room(id: String) -> Dictionary:
	match id:
		"sala1":
			var col := [
				[-3.4, -0.4, 3.4, 0.0, 2.4, 1],  # antepara da frente
				[-3.4, 10.95, 0.85, 11.35, 2.4, 1],  # antepara do fundo, à esquerda da porta
				[1.65, 10.95, 3.4, 11.35, 2.4, 1],  # à direita da porta
				[0.85, 10.95, 1.65, 11.35, 2.4, 1],  # vão da porta (passa-se pelo gatilho)
				[-3.4, 0.0, -2.98, 11.0, 2.4, 1],  # guarda-corpo esquerdo
				[2.98, 0.0, 3.4, 11.0, 2.4, 1],  # guarda-corpo direito
				[-2.85, 9.6, -2.25, 10.7, 0.5, 1],  # pilha de coletes
				[1.95, 10.35, 2.9, 10.9, 0.75, 1],  # mesa do rádio
				[1.3, 7.75, 1.9, 8.15, 0.2, 1],  # mala
			]
			for b in [[-2.6, 1.1, 0.25, 0.18], [2.5, 3.2, 0.25, 0.18], [-2.4, 8.8, 0.25, 0.18],  # isopores
					[2.55, 1.6, 0.22, 0.2], [2.3, 8.9, 0.22, 0.2], [-2.6, 6.1, 0.22, 0.2]]:  # sacos
				col.append([b[0] - b[2], b[1] - b[3], b[0] + b[2], b[1] + b[3], 0.4, 1])
			# redes (x do meio, z0, z1): 0,8 m de largura, colisão só para a protagonista
			for r in [[-1.85, 0.9, 3.5], [-1.95, 3.7, 6.3], [-1.85, 6.5, 9.1], [1.95, 0.9, 3.5], [1.85, 3.7, 6.3],
					[1.95, 6.5, 9.1], [-2.55, 2.2, 4.8], [2.55, 5.1, 7.7]]:
				col.append([r[0] - 0.42, r[1], r[0] + 0.42, r[2], 1.6, 8])
			# rodada 12c (decisão do CEO): vãos entre as redes e o guarda-corpo fechados para a
			# protagonista; ali as redes a escondiam das câmeras. O afogado continua passando.
			col.append([-2.98, 0.9, -2.27, 9.1, 1.6, 8])
			col.append([2.27, 0.9, 2.98, 9.1, 1.6, 8])
			return {
				"nome": "Salão das redes",
				"luzes": ["conves", "enfermaria"],
				"ambiente": Color(0.07, 0.08, 0.085),
				"neblina": Color(0.02, 0.035, 0.035), "neblina_faixa": Vector2(3.5, 13.0),
				"cameras_por_gatilho": true,
				"exames": ["redes", "radio", "trilha", "mala", "quadro"],
				"porta": {"no": "gatilho_porta", "destino": "sala2", "trancada": true,
					"chegada": Vector3(0.95, 0, 11.75), "chegada_olhar": Vector3(0, 0, 1)},
				"inimigos": [{"id": "afogado1", "no": "spawn_afogado_caido"}],
				"inicio_no": "spawn_enfermeira",
				"porta_aberta": false,
				"colisao": col,
			}
		"sala2":
			return {
				"nome": "Enfermaria de bordo",
				"luzes": ["enfermaria"],
				"ambiente": Color(0.07, 0.08, 0.085),
				"neblina": Color(0.02, 0.035, 0.035), "neblina_faixa": Vector2(3.5, 13.0),
				"cameras_mais_longe": ["cam_enfermaria", "cam_enfermaria_2"],
				"exames": [],
				"porta": {"pos": Vector3(1.25, 0, 11.35), "raio": 0.8, "destino": "sala1", "trancada": false,
					"chegada": Vector3(1.25, 0, 10.3), "chegada_olhar": Vector3(0, 0, -1)},
				"inimigos": [],
				"inicio": Vector3(0.95, 0, 11.75), "inicio_olhar": Vector3(0, 0, 1),
				"porta_aberta": true,
				"colisao": [
					[-1.0, 10.6, 0.85, 11.05, 2.3, 1],  # parede da porta, à esquerda
					[1.65, 10.6, 3.4, 11.05, 2.3, 1],  # à direita
					[0.85, 10.6, 1.65, 11.0, 2.3, 1],  # vão (volta pelo gatilho)
					[-1.0, 14.2, 3.4, 14.6, 2.3, 1],  # fundo
					[-1.0, 11.0, -0.6, 14.2, 2.3, 1],  # esquerda
					[3.0, 11.0, 3.4, 14.2, 2.3, 1],  # direita
					[-0.6, 12.0, 0.2, 13.95, 0.8, 1],  # maca
					[1.3, 13.85, 2.3, 14.2, 2.0, 1],  # armário
					[2.55, 12.2, 2.98, 12.8, 0.9, 1],  # pia
					[2.59, 13.24, 2.91, 13.56, 0.32, 1],  # balde
					[1.62, 11.0, 2.45, 11.16, 2.0, 1],  # porta aberta, encostada na parede (rodada 12c)
				],
			}
	return {}
