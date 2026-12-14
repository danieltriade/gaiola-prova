// Teste ponta a ponta da sala de prova (spec v0.1) no Chrome headless (WebGL2 por software).
// Uso: node t_sala.mjs <url> <pasta_prints>
import { launch, page, sleep } from './cdp.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const out = process.argv[3] || '/tmp/prints';
mkdirSync(out, { recursive: true });
const R = { url, checks: {} };
const ok = (k, v, info) => { R.checks[k] = { ok: !!v, info }; console.log((v ? 'OK   ' : 'FALHA') + ' ' + k + (info !== undefined ? ' ' + JSON.stringify(info) : '')); };
const b = await launch();
try {
  const P = await page(b);
  const t0 = Date.now();
  await P.goto(url + (url.includes('?') ? '&' : '?') + 'fps');
  await P.waitFor('window.gaiolaState && window.gaiolaState.sala', 90000);
  R.load_s = (Date.now() - t0) / 1000; R.bytes = P.bytes;
  ok('carregou', true, { segundos: R.load_s, MB: +(P.bytes / 1e6).toFixed(2) });
  await P.click(480, 360); await sleep(1500);
  await P.shot(out + '/01_inicio_ajuda.png');
  // 1a partida: linha do meio desligada (linha:99) para testar a chave sozinha
  await P.cmd('ajuda:0;titulo:0;linha:99');
  let s = await P.state();
  ok('inicio: sala1, camera C1, 6 balas, afogado caido', s.sala === 'sala1' && s.cam === 0 && s.tambor === 6 && s.reserva === 0 && s.inimigo_estado === 'caido', s);
  ok('afogado usa afogado.glb', s.afogado_glb, s.afogado_glb);
  ok('afogado caido em cima do chao', Math.abs(s.inimigo_y) < 0.1, { y: s.inimigo_y });
  ok('enfermeira usa enfermeira.glb', s.enfermeira_glb, s.enfermeira_glb);
  // sala do .glb: convés de x -3 a 3 e z 0 a 11; corredor central livre (x -1,3 a 1,3)
  // moderno anda e corre (2,0 e 3,5 m/s); C1 (rodada 12a) olha do meio para a entrada: W = -Z
  await P.cmd('tp:0,3.0,3.14'); await sleep(300); let a = await P.state();
  await P.down('KeyW'); await sleep(1000); await P.up('KeyW');
  s = await P.state();
  ok('moderno anda', Math.hypot(s.x - a.x, s.z - a.z) > 1.0, { d: +Math.hypot(s.x - a.x, s.z - a.z).toFixed(2) });
  await P.cmd('tp:0,3.0,3.14'); await sleep(300); a = await P.state();
  await P.down('ShiftLeft'); await P.down('KeyW'); await sleep(800); await P.up('KeyW'); await P.up('ShiftLeft');
  s = await P.state();
  ok('correr mais rapido que andar', Math.hypot(s.x - a.x, s.z - a.z) > 1.9, { d: +Math.hypot(s.x - a.x, s.z - a.z).toFixed(2) });
  // tanque
  await P.cmd('tp:0,1.5,3.14'); await P.press('KeyT'); await sleep(300);
  await P.down('KeyA'); await sleep(500); await P.up('KeyA');
  a = await P.state();
  ok('tanque gira no lugar', a.tanque && Math.abs(Math.abs(a.yaw) - 3.14) > 0.5 && Math.hypot(a.x, a.z - 1.5) < 0.05, { yaw: a.yaw });
  await P.down('KeyS'); await sleep(60); await P.down('ShiftLeft'); await sleep(500); await P.up('ShiftLeft'); await P.up('KeyS');
  s = await P.state();
  const dy = Math.abs(((s.yaw - a.yaw) % (2 * Math.PI) + 3 * Math.PI) % (2 * Math.PI) - Math.PI);
  ok('meia-volta no tanque', dy > 2.6, { antes: a.yaw, depois: s.yaw });
  await P.press('KeyT'); await sleep(200);
  s = await P.state();
  ok('afogado continua caido antes da chave e da linha do meio', s.inimigo_estado === 'caido' && !s.afogado_acordado, s.inimigo_estado);
  // trava de direção no corte C1 -> C2 (corte em z 3,8): na C1 S leva para +Z; segue em +Z sem desviar
  // depois do corte (a C2 olha para +Z, onde S passaria a levar para -Z)
  await P.cmd('tp:0,2.8,3.14'); await sleep(300);
  await P.down('KeyS'); await sleep(900);
  s = await P.state(); const cut = s.cam;
  await sleep(400); await P.up('KeyS');
  const s2 = await P.state();
  // direção antes do corte (C1) e depois (C2) iguais; sem a trava viraria ~25 graus (frente da C2)
  const ang1 = Math.atan2(s.x - 0, s.z - 2.8) * 180 / Math.PI, ang2 = Math.atan2(s2.x - s.x, s2.z - s.z) * 180 / Math.PI;
  ok('corte de camera andando mantem direcao', cut === 1 && s2.z > s.z + 0.3 && Math.abs(ang1 - ang2) < 8, { cam: cut, graus_antes: +ang1.toFixed(1), graus_depois: +ang2.toFixed(1) });
  // chave na mala: pega, ganha 2 balas e o afogado levanta
  await P.cmd('tp:1.0,7.6,-1.57'); await sleep(400);
  s = await P.state();
  await P.press('KeyE'); await sleep(500);
  const sk = await P.state();
  ok('pegar a chave na mala (+2 balas)', s.exame_perto === 'mala' && sk.chave && sk.reserva === 2 && sk.texto.startsWith('Uma chave'), { perto: s.exame_perto, chave: sk.chave, reserva: sk.reserva });
  await P.shot(out + '/03_chave_mala.png');
  await P.press('KeyE'); await sleep(1200);
  s = await P.state();
  ok('afogado levanta ao pegar a chave', s.afogado_acordado && ['levantar', 'perseguir'].includes(s.inimigo_estado), s.inimigo_estado);
  await P.cmd('tp:0.3,4.2,3.14'); await sleep(700);
  await P.shot(out + '/04_afogado_levantando.png');
  await sleep(2500);
  s = await P.state();
  ok('afogado persegue depois de levantar', ['perseguir', 'atacar', 'segurando', 'recuar'].includes(s.inimigo_estado), s.inimigo_estado);
  // print de perto do afogado (câmera C3, no fundo, olhando de volta)
  await P.cmd('congelar:1;tp:0.6,9.6,0;inimigo:0.3,8.1,3.14'); await sleep(900);
  await P.shot(out + '/04b_afogado_de_perto.png');
  // agarrão
  await P.cmd('vida:100;tp:0,2.0,3.14;inimigo:0,3.3,0'); await sleep(300);
  await P.cmd('congelar:0');
  await P.waitFor('window.gaiolaState && window.gaiolaState.agarrada', 6000).catch(() => {}); await sleep(400);
  s = await P.state();
  await P.shot(out + '/05_agarrao.png');
  ok('afogado agarra (mordida + dano continuo)', s.hp <= 80, { hp: s.hp, agarrada: s.agarrada, inimigo: s.inimigo_estado });
  await P.waitFor('window.gaiolaState && window.gaiolaState.agarrada', 6000).catch(() => {});
  for (let i = 0; i < 6; i++) { await P.press('KeyE', 60); await sleep(60); }
  // confere logo que solta (depois de 2 s de espera o afogado pode agarrar de novo, como na spec)
  await P.waitFor('window.gaiolaState && !window.gaiolaState.agarrada', 3000).catch(() => {});
  s = await P.state();
  ok('solta do agarrao', !s.agarrada && s.hp > 0, { hp: s.hp, agarrada: s.agarrada, inimigo: s.inimigo_estado });
  // 2 tiros na cabeça matam
  await P.cmd('congelar:1'); await P.waitFor('window.gaiolaState && !window.gaiolaState.agarrada', 6000).catch(() => {});
  await P.cmd('vida:100;tp:0,3.6,3.14;inimigo:0,5.9,0'); await sleep(700);  // cabeça só de perto (até 3 m)
  await P.down('KeyK'); await sleep(300); await P.down('KeyW'); await sleep(300);
  s = await P.state();
  ok('mira automatica e mira alta', s.mirando && s.mira === 2 && Math.abs(Math.abs(s.yaw) - 3.14) < 0.4, { yaw: s.yaw, mira: s.mira });
  for (let i = 0; i < 2; i++) { await P.down('Space'); await sleep(60); if (i === 0) await P.shot(out + '/06_tiro_cabeca.png'); await sleep(40); await P.up('Space'); await sleep(700); }
  await P.up('KeyW'); await P.up('KeyK'); await P.cmd('congelar:0'); await sleep(1500);
  s = await P.state();
  ok('2 tiros na cabeca derrubam o afogado', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, hp: s.inimigo_hp, tambor: s.tambor });
  await P.shot(out + '/07_afogado_morto.png');
  // porta abre com a chave (cadeado some, porta gira) e leva à enfermaria
  await P.cmd('tp:1.25,10.4,3.14'); await sleep(400);
  await P.press('KeyE'); await sleep(500);
  s = await P.state();
  ok('porta aceita a chave', s.texto.startsWith('A chave'), s.texto);
  await P.press('KeyE'); await sleep(3000);
  s = await P.state();
  ok('porta leva a enfermaria (sala 2)', s.sala === 'sala2', s.sala);
  await P.shot(out + '/08_enfermaria.png');
  await P.cmd('tp:1.0,11.75,0'); await sleep(300); await P.press('KeyE'); await sleep(2200);
  s = await P.state();
  ok('volta com o afogado ainda morto', s.sala === 'sala1' && s.inimigo_estado === 'morto', { sala: s.sala, inimigo: s.inimigo_estado });
  // 2a partida: linha do meio (z 5,5), examináveis, porta trancada, 4 tiros no corpo
  await P.cmd('recomecar'); await sleep(1500); await P.cmd('ajuda:0;titulo:0;linha:5.5');
  s = await P.state();
  ok('recomeca com afogado caido e sem chave', s.inimigo_estado === 'caido' && !s.chave && s.tambor === 6, s.inimigo_estado);
  await P.cmd('congelar:1');
  // porta trancada sem chave
  await P.cmd('tp:1.25,10.4,3.14'); await sleep(400);
  s = await P.state();
  ok('aviso da porta', s.porta_perto, s.porta_perto);
  await P.press('KeyE'); await sleep(500);
  s = await P.state();
  ok('porta trancada sem chave', s.sala === 'sala1' && s.texto.startsWith('Trancada'), s.texto);
  await P.press('KeyE'); await sleep(400);
  // examinaveis (pontos exam_* do .glb)
  for (const [id, tp, ini] of [['radio', '1.5,10.0,-1.57', 'Um bolero'], ['trilha', '-0.6,9.3,1.57', 'Lodo'], ['quadro', '-0.12,10.0,3.14', 'Manaus'], ['redes', '-1.2,8.2,1.14', 'Dezenas']]) {
    await P.cmd('tp:' + tp); await sleep(400);
    s = await P.state();
    await P.press('KeyE'); await sleep(500);
    const s2 = await P.state();
    ok('examinar ' + id, s.exame_perto === id && s2.texto.startsWith(ini), { perto: s.exame_perto, texto: s2.texto.slice(0, 30) });
    if (id === 'radio') await P.shot(out + '/02_examinar_radio.png');
    await P.press('KeyE'); await sleep(400);
  }
  ok('passar da linha do meio levanta o afogado', (await P.state()).afogado_acordado, true);
  await P.cmd('congelar:0');
  // câmeras pelos gatilhos do .glb (cortes em z 3,8 e 7,6)
  for (const [i, pos] of [[0, '0,2,3.14'], [1, '0,5,3.14'], [2, '0,9,3.14']]) {
    await P.cmd('tp:' + pos); await sleep(400);
    s = await P.state();
    ok('camera C' + (i + 1) + ' pela posicao', s.cam === i, { cam: s.cam });
  }
  await P.cmd('congelar:1;vida:100;tp:0,3.6,3.14;inimigo:0,6.8,0'); await sleep(700);
  await P.down('KeyK'); await sleep(300);
  for (let i = 0; i < 4; i++) { await P.press('Space', 80); await sleep(700); }
  await P.up('KeyK'); await P.cmd('congelar:0'); await sleep(1200);
  s = await P.state();
  ok('4 tiros no corpo derrubam o afogado', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, tambor: s.tambor, reserva: s.reserva });
  // comparação sem o efeito
  await P.cmd('tp:0.3,1.6,3.14;ps1:0'); await sleep(500);
  await P.shot(out + '/09_sem_efeito_ps1.png');
  await P.cmd('ps1:1');
  // FPS
  await P.cmd('tp:0,1.0,3.14'); await sleep(1500);
  const fps = [];
  for (let i = 0; i < 8; i++) { await sleep(1000); fps.push((await P.state()).fps); }
  R.fps = fps; s = await P.state(); R.fps_min = s.fps_min; R.pior_ms = s.pior_ms;
  console.log('FPS (Chrome headless, WebGL2 por software):', fps.join(' '), 'min', s.fps_min);
  ok('FPS: media e minimo dos ultimos 5 s', s.fps_media_5s > 0 && s.fps_min_5s > 0 && s.fps_min_5s <= s.fps_media_5s + 0.5 && s.pior_ms_5s > 0, { media: s.fps_media_5s, min: s.fps_min_5s, pior_ms: s.pior_ms_5s });
  R.errors = P.errors; R.bad = P.bad;
  ok('sem erros no console', P.errors.length === 0, P.errors.slice(0, 5));
  ok('sem 4xx/5xx', P.bad.length === 0, P.bad);
} finally {
  writeFileSync(out + '/resultado.json', JSON.stringify(R, null, 2));
  b.close();
}
