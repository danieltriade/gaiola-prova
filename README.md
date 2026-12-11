# Gaiola - sala de prova

Spike técnico do survival horror **Gaiola** (estilo PS1, original), com a spec do Game Designer v0.1 e a arte v0.1 do Diretor de Arte (`enfermeira.glb`, `afogado.glb`, `sala_conves_enfermaria.glb`). Sem som por enquanto.

**Jogar no navegador do PC:** https://danieltriade.github.io/gaiola-prova/

## O que tem
- Convés das redes (6 x 11 m, redes balançando) com 3 câmeras fixas do .glb (C1 entrada, C2 baixa entre as redes, C3 fundo), trocadas pelos gatilhos `gatilho_c1..c3`; enfermaria de bordo atrás da porta trancada (câmera `cam_enfermaria`).
- Controle **moderno** (padrão, com trava de direção no corte de câmera) e **tanque** (tecla T).
- Revólver de 6 com recarga instantânea; 8 balas na sala (6 + 2 na mala). Mira automática que trava no afogado; a altura (pernas, corpo, cabeça) aparece num marcador sobre o alvo e o tronco e os braços inclinam junto.
- Chave de ferro na mala; porta trancada que abre com ela. Textos de exame: redes, rádio, trilha de lodo, mala, quadro de paradas.
- Afogado começa caído debaixo da rede (`spawn_afogado_caido`) e levanta ao pegar a chave ou ao passar de z 8,3, perto da mala (`linha_do_meio_z`); persegue devagar, agarra (aperte E repetido para se soltar), cai com 4 tiros no corpo ou 2 na cabeça.
- Efeito PS1: 320x240 sem filtro, jitter de vértice, textura afim, luz por vértice, neblina, dithering 15 bits (F2 liga e desliga).

## Dados
Valores de jogo em `dados/prova.json` (os ainda em ajuste estão listados em `_placeholder`). As animações tocam aceleradas na proporção velocidade da spec / velocidade da animação, para o pé não deslizar.

## Controles
| Ação | Teclado e mouse | Controle |
|---|---|---|
| Andar | WASD ou setas | analógico esquerdo ou direcional |
| Correr | Shift | B |
| Examinar, pegar, abrir porta, soltar-se | E, Espaço, clique | A |
| Mirar (trava no afogado à frente) | botão direito ou K | RB ou LT |
| Mirando: pernas, corpo, cabeça | mouse para cima/baixo ou W/S | analógico para cima/baixo |
| Mirando: girar (solta a trava) | mouse para os lados ou A/D | analógico para os lados |
| Atirar (mirando) | clique, Espaço ou J | A ou RT |
| Recarregar | Q | X |
| Moderno / tanque | T | Back |
| Ajuda, efeito PS1, FPS | F1, F2, F3 | |
| Modo de teste (estado, animação e posição do afogado e da enfermeira, distância) | F4 ou Tab | |
| Reiniciar a sala | R | Start |

Tanque: trás + Shift faz meia-volta. R reinicia a sala a qualquer momento. `?fps` na URL mostra o FPS desde o início.

## Técnica
- Godot 4.7.2, GDScript, renderer Compatibility (WebGL 2). Export web **sem threads** (dispensa SharedArrayBuffer e cabeçalhos especiais).
- O GitHub Actions (`.github/workflows/pages.yml`) baixa o Godot, importa, exporta e publica a cada push na `main`.
- `scripts/rooms.gd`: o que o .glb não traz (colisão em caixas simples, porta, nome, ambiente). Câmeras, gatilhos, pontos de exame `exam_*`, luzes `luz_*` e pontos de nascimento vêm dos nós do `.glb`. `shaders/ps1.gdshader`: material PS1 (também recorta o magenta das texturas do Diretor de Arte). `scripts/ps1.gd`: carrega os .glb e troca os materiais pelo PS1.
- Teste ponta a ponta no Chrome headless: `node testes/t_sala.mjs <url> <pasta_prints>` e `node testes/t_estados.mjs <url> <pasta_prints>` (afogado visível em cada estado, sem reposicioná-lo) e `node testes/t_mira.mjs <url> <pasta_prints>` (mira com mouse e teclado) (Node 22).
- Animações: interpolação linear por padrão; `"animacao_interpolacao": "degrau"` em `dados/prova.json` toca em degrau de 15 qps, como no PS1.

## Rodada 6 (som, agarrão, mira por peso, redes do .glb)

- Som pelo `audio/manifest.json` do Diretor de Áudio (`scripts/som.gd`): volume sugerido e loop de cada arquivo, buses Ambiente/Radio/SFX/Musica, limitador -1 dB, até 16 vozes.
- No navegador o som só liga no primeiro clique ou tecla (no PC liga direto).
- Bolero 3D no rádio do convés; quando o afogado levanta o rádio corta (clique de desligar no mesmo ponto), entra o estinger e o rádio não religa (só no R).
- Enfermeira: `agarrada` em loop durante o agarrão e `soltar` (0,73 s, recuo de 0,6 m por código).
- Mira: `mirar_baixo`, `mirar_parada` e `mirar_alto` misturadas por peso (`scripts/aim_blend.gd`).
- Redes `rede_0..7` balançam pelo `extras` do .glb; a do afogado acalma depois que ele levanta.
- Testes: `testes/t_som.mjs` (12), `t_estados.mjs` (14), `t_mira.mjs` (8), `t_sala.mjs` (35).

## Rodada 7 (mira no esquema clássico, mãos firmes)

- Segurar botão direito, K ou R1/RB: para no lugar, saca e vira para o afogado mais próximo à frente.
- W/S (ou setas) mira alto/baixo só enquanto seguradas; soltou, volta ao meio. A/D gira devagar no lugar. O mouse não mexe a mira. Sem marcador na tela.
- Atirar: clique, Espaço, J ou X/A. Dano em `dados/prova.json`: cabeça 2 (mira alta até `cabeca_distancia_max_m` = 3 m; mais longe pega o corpo), corpo 1, pernas 1 (afogado com 4 de vida).
- Mãos firmes: `scripts/aim_blend.gd` trava todos os ossos na pose do quadro 0 de mirar_baixo/parada/alto (troca em 0,1 s); só a cabeça respira. O balanço vinha do sacar (`mirar`) que se repetia em laço; agora toca uma vez.
- `t_mira.mjs` (15) mede a mão direita: 0 mm de variação nas três alturas.
- Enfermeira v3 do Diretor de Arte (poses de mira fixas, sacar termina em mirar_parada, coice volta à pose). A trava de braços por código ficou só como proteção.

## Rodada 9 (modo nítido, opcional)

- `?nitido` no link ou F5 no jogo: imagem 480x360 (em vez de 320x240), tremor de vértice pela metade e sombra suave sob os personagens. Desligado por padrão; o Daniel decide se vira o padrão.
- Os estudos de cenário pré-renderizado e de visual PS2 ficaram fora do jogo publicado (DEC-013, itens 19 e 20); o código está na Base Central.
