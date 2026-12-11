// Teste ponta a ponta da sala de prova no Chrome headless (WebGL2 por software).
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
  await P.click(480, 360);
  await sleep(1500);
  await P.shot(out + '/01_inicio_ajuda.png');
  await P.cmd('ajuda:0;titulo:0');
  let s = await P.state();
  ok('sala1 camera 0 no inicio', s.sala === 'sala1' && s.cam === 0, s);
  // moderno: anda para a direita da tela
  await P.cmd('tp:-4.5,0.3,0'); s = await P.state();
  const x0 = s.x, z0 = s.z;
  await P.down('KeyW'); await sleep(1200); await P.up('KeyW');
  s = await P.state();
  ok('modo moderno anda', Math.hypot(s.x - x0, s.z - z0) > 1.0, { de: [x0, z0], para: [s.x, s.z] });
  await P.shot(out + '/02_moderno_andando.png');
  // correr
  await P.cmd('tp:-4.5,0.3,0');
  let a = await P.state();
  await P.down('ShiftLeft'); await P.down('KeyW'); await sleep(800); await P.up('KeyW'); await P.up('ShiftLeft');
  s = await P.state();
  ok('correr (>2 m em 0,8 s)', Math.hypot(s.x - a.x, s.z - a.z) > 2.0, { dist: +Math.hypot(s.x - a.x, s.z - a.z).toFixed(2) });
  // tanque
  await P.cmd('tp:-5,2.5,0'); await P.press('KeyT'); await sleep(300);
  s = await P.state();
  ok('troca para tanque', s.tanque === true, s.tanque);
  await P.down('KeyA'); await sleep(500); await P.up('KeyA');
  a = await P.state();
  ok('tanque gira no lugar', Math.abs(a.yaw) > 0.5 && Math.hypot(a.x + 5, a.z - 2.5) < 0.05, { yaw: a.yaw });
  await P.down('KeyW'); await sleep(1000); await P.up('KeyW');
  s = await P.state();
  const dx = s.x - a.x, dz = s.z - a.z, fx = -Math.sin(a.yaw), fz = -Math.cos(a.yaw);
  ok('tanque anda para a frente do corpo', (dx * fx + dz * fz) > 1.0, { dx, dz });
  await P.shot(out + '/03_tanque.png');
  // meia-volta
  a = await P.state();
  await P.down('KeyS'); await sleep(60); await P.down('ShiftLeft'); await sleep(500); await P.up('ShiftLeft'); await P.up('KeyS');
  s = await P.state();
  let dy = Math.abs(((s.yaw - a.yaw) % (2 * Math.PI) + 3 * Math.PI) % (2 * Math.PI) - Math.PI);
  ok('meia-volta no tanque (~180 graus)', dy > 2.6, { antes: a.yaw, depois: s.yaw });
  await P.press('KeyT'); await sleep(200);
  // câmeras
  for (const [i, pos] of [[0, '-5,1.5,0'], [1, '0.5,2.8,-2'], [2, '5,0.5,-1.5']]) {
    await P.cmd('tp:' + pos); await sleep(400);
    s = await P.state();
    ok('camera ' + i + ' pela posicao', s.cam === i, { cam: s.cam, x: s.x, z: s.z });
    await P.shot(out + `/04_camera_${i}.png`);
  }
  // troca de câmera andando (moderno): sai da zona 0 para a 1 sem inverter
  await P.cmd('tp:-3,1.8,-1.57'); await sleep(300);
  await P.down('KeyA'); await sleep(2000);
  s = await P.state();
  const midcam = s.cam;
  await sleep(800); await P.up('KeyA');
  const s2 = await P.state();
  ok('corte de camera andando mantem direcao', midcam === 1 && s2.x > s.x, { cam: midcam, x1: s.x, x2: s2.x });
  // inimigo ataca
  await P.cmd('tp:1.0,-1.2,-1.57;inimigo:2.6,-1.2,1.57'); await sleep(3500);
  s = await P.state();
  ok('inimigo persegue e ataca', s.hp < 100, { hp: s.hp, inimigo: s.inimigo_estado });
  await P.shot(out + '/05_ataque_inimigo.png');
  // mirar e atirar
  await P.cmd('vida:100;tp:-0.8,2.6,0;inimigo:3.2,2.6,1.57'); await sleep(200);
  await P.down('KeyK'); await sleep(300);
  s = await P.state();
  ok('mirar vira para o inimigo (mira automatica)', s.mirando && Math.abs(s.yaw + 1.57) < 0.5, { yaw: s.yaw });
  let shotDone = false;
  for (let i = 0; i < 5; i++) {
    await P.down('Space'); await sleep(50);
    if (i === 1 && !shotDone) { await P.shot(out + '/06_tiro.png'); shotDone = true; }
    await sleep(40); await P.up('Space'); await sleep(550);
  }
  await P.up('KeyK');
  await sleep(1000);
  s = await P.state();
  ok('4 tiros derrubam o inimigo', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, balas: s.balas });
  await P.shot(out + '/07_inimigo_caido.png');
  // porta para a sala 2
  await P.cmd('tp:6.0,1.0,-1.57'); await sleep(400);
  s = await P.state();
  ok('aviso da porta', s.porta_perto, s.porta_perto);
  await P.shot(out + '/08_porta.png');
  await P.press('KeyE'); await sleep(2200);
  s = await P.state();
  ok('porta leva a sala 2', s.sala === 'sala2', s.sala);
  await P.shot(out + '/09_sala2.png');
  await P.cmd('tp:-3.0,0,1.57'); await P.press('KeyE'); await sleep(2200);
  s = await P.state();
  ok('volta para a sala 1 com inimigo ainda caido', s.sala === 'sala1' && s.inimigo_estado === 'morto', { sala: s.sala, inimigo: s.inimigo_estado });
  // efeito desligado para comparação
  await P.cmd('tp:0.5,2.8,-2;ps1:0'); await sleep(500);
  await P.shot(out + '/10_sem_efeito_ps1.png');
  await P.cmd('ps1:1');
  // FPS: 12 s andando em círculo
  await P.cmd('tp:0.5,1.5,0'); await sleep(1500);
  const fps = [];
  await P.down('KeyW');
  for (let i = 0; i < 12; i++) { await P.press(i % 2 ? 'KeyA' : 'KeyD', 300); await sleep(700); fps.push((await P.state()).fps); }
  await P.up('KeyW');
  R.fps = fps; s = await P.state(); R.fps_min = s.fps_min; R.pior_ms = s.pior_ms;
  console.log('FPS (Chrome headless, WebGL2 por software):', fps.join(' '), 'min', s.fps_min, 'pior quadro ms', s.pior_ms);
  R.errors = P.errors; R.bad = P.bad;
  ok('sem erros no console', P.errors.length === 0, P.errors.slice(0, 5));
  ok('sem 4xx/5xx', P.bad.length === 0, P.bad);
} finally {
  writeFileSync(out + '/resultado.json', JSON.stringify(R, null, 2));
  b.close();
}
