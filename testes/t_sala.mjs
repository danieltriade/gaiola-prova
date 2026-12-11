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
  await P.cmd('ajuda:0;titulo:0');
  let s = await P.state();
  ok('inicio: sala1, camera C1, 6 balas, afogado caido', s.sala === 'sala1' && s.cam === 0 && s.tambor === 6 && s.reserva === 0 && s.inimigo_estado === 'caido', s);
  ok('afogado usa afogado.glb', s.afogado_glb, s.afogado_glb);
  // moderno anda e corre (2,0 e 3,5 m/s)
  await P.cmd('tp:-4.5,0,-1.57'); let a = await P.state();
  await P.down('KeyD'); await sleep(1000); await P.up('KeyD');
  s = await P.state();
  ok('moderno anda', Math.hypot(s.x - a.x, s.z - a.z) > 1.0, { d: +Math.hypot(s.x - a.x, s.z - a.z).toFixed(2) });
  await P.cmd('tp:-5,0,-1.57'); a = await P.state();
  await P.down('ShiftLeft'); await P.down('KeyD'); await sleep(800); await P.up('KeyD'); await P.up('ShiftLeft');
  s = await P.state();
  ok('correr mais rapido que andar', Math.hypot(s.x - a.x, s.z - a.z) > 1.6, { d: +Math.hypot(s.x - a.x, s.z - a.z).toFixed(2) });
  // tanque
  await P.cmd('tp:-4.5,0,0'); await P.press('KeyT'); await sleep(300);
  await P.down('KeyA'); await sleep(500); await P.up('KeyA');
  a = await P.state();
  ok('tanque gira no lugar', a.tanque && Math.abs(a.yaw) > 0.5 && Math.hypot(a.x + 4.5, a.z) < 0.05, { yaw: a.yaw });
  await P.down('KeyS'); await sleep(60); await P.down('ShiftLeft'); await sleep(500); await P.up('ShiftLeft'); await P.up('KeyS');
  s = await P.state();
  const dy = Math.abs(((s.yaw - a.yaw) % (2 * Math.PI) + 3 * Math.PI) % (2 * Math.PI) - Math.PI);
  ok('meia-volta no tanque', dy > 2.6, { antes: a.yaw, depois: s.yaw });
  await P.press('KeyT'); await sleep(200);
  // examinar as redes (antes da linha do meio): o afogado continua caído
  await P.cmd('tp:-2.6,0.1,3.14'); await sleep(400);
  s = await P.state(); await P.press('KeyE'); await sleep(500);
  let sx = await P.state();
  ok('examinar redes', s.exame_perto === 'redes' && sx.texto.startsWith('Dezenas'), sx.texto.slice(0, 30));
  await P.press('KeyE'); await sleep(400);
  s = await P.state();
  ok('afogado continua caido antes da chave e da linha do meio', s.inimigo_estado === 'caido' && !s.afogado_acordado, s.inimigo_estado);
  // trava de direção no corte C1 -> C2
  // em C1, W + A anda ao longo do corredor (+X); a trava mantém isso depois do corte
  await P.cmd('tp:-2.9,0,-1.57'); await sleep(300);
  await P.down('KeyW'); await P.down('KeyA'); await sleep(900);
  s = await P.state(); const cut = s.cam;
  await sleep(400); await P.up('KeyA'); await P.up('KeyW');
  const s2 = await P.state();
  ok('corte de camera andando mantem direcao', cut === 1 && s2.x > s.x + 0.3, { cam: cut, x1: s.x, x2: s2.x });
  // chave na mala: pega, ganha 2 balas e o afogado levanta
  await P.cmd('tp:-1.0,2.2,3.14'); await sleep(400);
  s = await P.state();
  await P.press('KeyE'); await sleep(500);
  const sk = await P.state();
  ok('pegar a chave na mala (+2 balas)', s.exame_perto === 'mala' && sk.chave && sk.reserva === 2 && sk.texto.startsWith('Uma chave'), { chave: sk.chave, reserva: sk.reserva });
  await P.shot(out + '/03_chave_mala.png');
  await P.press('KeyE'); await sleep(1200);
  s = await P.state();
  ok('afogado levanta ao pegar a chave', s.afogado_acordado && ['levantar', 'perseguir'].includes(s.inimigo_estado), s.inimigo_estado);
  await P.cmd('tp:-1.0,-0.2,-1.57'); await sleep(700);
  await P.shot(out + '/04_afogado_levantando.png');
  await sleep(2500);
  s = await P.state();
  ok('afogado persegue depois de levantar', ['perseguir', 'atacar', 'segurando', 'recuar'].includes(s.inimigo_estado), s.inimigo_estado);
  // print de perto do afogado (câmera C3)
  await P.cmd('congelar:1;tp:4.8,-0.4,1.57;inimigo:3.3,-0.1,-1.57'); await sleep(700);
  await P.shot(out + '/04b_afogado_de_perto.png');
  await P.cmd('tp:-4.5,0,-1.57;congelar:0'); await sleep(300);
  s = await P.state();
  // agarrão
  await P.cmd(`vida:100;tp:${s.inimigo_x - 1.0},${s.inimigo_z},-1.57`); await sleep(2600);
  s = await P.state();
  await P.shot(out + '/05_agarrao.png');
  ok('afogado agarra (mordida + dano continuo)', s.hp <= 80, { hp: s.hp, agarrada: s.agarrada, inimigo: s.inimigo_estado });
  await P.waitFor('window.gaiolaState && window.gaiolaState.agarrada', 6000).catch(() => {});
  for (let i = 0; i < 6; i++) { await P.press('KeyE', 60); await sleep(60); }
  await sleep(1500);
  s = await P.state();
  ok('solta do agarrao', !s.agarrada && s.hp > 0, { hp: s.hp });
  // 2 tiros na cabeça matam
  await P.waitFor('window.gaiolaState && !window.gaiolaState.agarrada', 6000).catch(() => {});
  await P.cmd(`congelar:1;vida:100;tp:-3.0,0.0,0;inimigo:0.5,0.0,1.57`); await sleep(700);
  await P.down('KeyK'); await sleep(300); await P.down('KeyW'); await sleep(300);
  s = await P.state();
  ok('mira automatica e mira alta', s.mirando && s.mira === 2 && Math.abs(s.yaw + 1.57) < 0.4, { yaw: s.yaw, mira: s.mira });
  for (let i = 0; i < 2; i++) { await P.down('Space'); await sleep(60); if (i === 0) await P.shot(out + '/06_tiro_cabeca.png'); await sleep(40); await P.up('Space'); await sleep(700); }
  await P.up('KeyW'); await P.up('KeyK'); await P.cmd('congelar:0'); await sleep(1500);
  s = await P.state();
  ok('2 tiros na cabeca derrubam o afogado', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, hp: s.inimigo_hp, tambor: s.tambor });
  await P.shot(out + '/07_afogado_morto.png');
  // porta abre com a chave e leva à sala 2
  await P.cmd('tp:5.35,-2.7,0'); await sleep(400);
  await P.press('KeyE'); await sleep(500);
  s = await P.state();
  ok('porta aceita a chave', s.texto.startsWith('A chave'), s.texto);
  await P.press('KeyE'); await sleep(2200);
  s = await P.state();
  ok('porta leva a sala 2', s.sala === 'sala2', s.sala);
  await P.shot(out + '/08_sala2.png');
  await P.cmd('tp:-2.8,0,1.57'); await P.press('KeyE'); await sleep(2200);
  s = await P.state();
  ok('volta com o afogado ainda morto', s.sala === 'sala1' && s.inimigo_estado === 'morto', { sala: s.sala, inimigo: s.inimigo_estado });
  // segunda partida: linha do meio, examináveis, porta trancada, 4 tiros no corpo
  await P.cmd('recomecar'); await sleep(1500); await P.cmd('ajuda:0;titulo:0');
  s = await P.state();
  ok('recomeca com afogado caido e sem chave', s.inimigo_estado === 'caido' && !s.chave && s.tambor === 6, s.inimigo_estado);
  await P.cmd('congelar:1');
  // porta trancada sem chave
  await P.cmd('tp:5.35,-2.7,0'); await sleep(400);
  s = await P.state();
  ok('aviso da porta', s.porta_perto, s.porta_perto);
  await P.press('KeyE'); await sleep(500);
  s = await P.state();
  ok('porta trancada sem chave', s.sala === 'sala1' && s.texto.startsWith('Trancada'), s.texto);
  await P.press('KeyE'); await sleep(400);
  // examinaveis
  for (const [id, tp, ini] of [['radio', '4.4,-2.3,0', 'Um bolero'], ['trilha', '2.9,0.1,3.14', 'Lodo'], ['quadro', '2.05,-2.7,0', 'Manaus'], ['redes', '-2.6,0.1,3.14', 'Dezenas']]) {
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
  // câmeras por posição
  for (const [i, pos] of [[0, '-4,0.3,-1.57'], [1, '0.5,0.3,-1.57'], [2, '4.5,-0.5,3.14']]) {
    await P.cmd('tp:' + pos); await sleep(400);
    s = await P.state();
    ok('camera C' + (i + 1) + ' pela posicao', s.cam === i, { cam: s.cam });
  }
  await P.cmd('congelar:1;vida:100;tp:-3.0,0.0,0;inimigo:0.5,0.0,1.57'); await sleep(700);
  await P.down('KeyK'); await sleep(300);
  for (let i = 0; i < 4; i++) { await P.press('Space', 80); await sleep(700); }
  await P.up('KeyK'); await P.cmd('congelar:0'); await sleep(1200);
  s = await P.state();
  ok('4 tiros no corpo derrubam o afogado', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, tambor: s.tambor, reserva: s.reserva });
  // comparação sem o efeito
  await P.cmd('tp:0.3,0.2,-1.57;ps1:0'); await sleep(500);
  await P.shot(out + '/09_sem_efeito_ps1.png');
  await P.cmd('ps1:1');
  // FPS
  await P.cmd('tp:-4,0.2,-1.57'); await sleep(1500);
  const fps = [];
  for (let i = 0; i < 8; i++) { await sleep(1000); fps.push((await P.state()).fps); }
  R.fps = fps; s = await P.state(); R.fps_min = s.fps_min; R.pior_ms = s.pior_ms;
  console.log('FPS (Chrome headless, WebGL2 por software):', fps.join(' '), 'min', s.fps_min);
  R.errors = P.errors; R.bad = P.bad;
  ok('sem erros no console', P.errors.length === 0, P.errors.slice(0, 5));
  ok('sem 4xx/5xx', P.bad.length === 0, P.bad);
} finally {
  writeFileSync(out + '/resultado.json', JSON.stringify(R, null, 2));
  b.close();
}
