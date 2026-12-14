// Afogado visível em cada estado, sem reposicionar o inimigo (o comando "inimigo:" escondia o bug
// da rodada 3: com a colisão desligada ele atravessava o chão). Prints com o modo de teste (F4) ligado.
// Uso: node t_estados.mjs <url> <pasta_prints>
import { launch, page, sleep } from './cdp.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const out = process.argv[3] || '/tmp/estados';
mkdirSync(out, { recursive: true });
const R = { url, checks: {} };
const ok = (k, v, info) => { R.checks[k] = { ok: !!v, info }; console.log((v ? 'OK   ' : 'FALHA') + ' ' + k + (info !== undefined ? ' ' + JSON.stringify(info) : '')); };
const chao = (s) => Math.abs(s.inimigo_y) < 0.1;
const b = await launch();
try {
  const P = await page(b);
  await P.goto(url + (url.includes('?') ? '&' : '?') + 'fps');
  await P.waitFor('window.gaiolaState && window.gaiolaState.sala', 90000);
  await P.click(480, 360); await sleep(1500);
  await P.cmd('ajuda:0;titulo:0;teste:1'); await sleep(4000);
  let s = await P.state();
  ok('caido: continua no chao depois de 5 s', s.inimigo_estado === 'caido' && chao(s), { y: s.inimigo_y, anim: s.inimigo_anim });
  // anda pelo corredor até a C2, como o Daniel (rodada 12a: a C1 olha para a entrada, S leva para +Z)
  await P.cmd('tp:0.3,3.0,3.14'); await sleep(300);
  await P.down('KeyS'); await sleep(900); await P.up('KeyS'); await sleep(400);
  s = await P.state();
  ok('caido: visivel na C2', s.cam === 1 && s.inimigo_na_tela && chao(s) && s.inimigo_anim === 'caido', { cam: s.cam, na_tela: s.inimigo_na_tela, y: s.inimigo_y, z: s.z });
  await P.shot(out + '/01_caido_C2.png');
  await P.cmd('ps1:0'); await sleep(400); await P.shot(out + '/01b_caido_C2_sem_ps1.png'); await P.cmd('ps1:1');
  // pega a chave: levanta
  await P.cmd('tp:1.0,7.3,-1.57'); await sleep(400);
  await P.press('KeyE'); await sleep(500); await P.press('KeyE'); await sleep(900);
  s = await P.state();
  ok('levantar: ao pegar a chave, no chao e na tela', s.chave && s.inimigo_estado === 'levantar' && chao(s) && s.inimigo_na_tela, { estado: s.inimigo_estado, anim: s.inimigo_anim, cam: s.cam, y: s.inimigo_y });
  await P.shot(out + '/02_levantando.png');
  await sleep(2400);
  s = await P.state();
  ok('andando: persegue no chao com andar_lento', ['perseguir', 'atacar', 'segurando'].includes(s.inimigo_estado) && chao(s), { estado: s.inimigo_estado, anim: s.inimigo_anim, y: s.inimigo_y });
  // a enfermeira volta para a entrada (C1): o afogado atravessa o corredor até ela
  await P.cmd('tp:0.3,1.6,0'); await sleep(2500);
  s = await P.state();
  ok('andando: visivel', s.inimigo_na_tela && s.inimigo_anim === 'andar_lento' && chao(s), { cam: s.cam, anim: s.inimigo_anim, na_tela: s.inimigo_na_tela });
  await P.shot(out + '/03_andando.png');
  // deixa ele chegar e agarrar
  await P.cmd('vida:100');
  await P.waitFor('window.gaiolaState && window.gaiolaState.agarrada', 15000).catch(() => {});
  await sleep(300);
  s = await P.state();
  ok('agarrando: agarra, no chao e na tela', s.agarrada && s.inimigo_estado === 'segurando' && chao(s) && s.inimigo_na_tela, { anim: s.inimigo_anim, enfermeira: s.enfermeira_anim, hp: s.hp });
  ok('enfermeira reage ao agarrao com a animacao agarrada', s.enfermeira_anim === 'agarrada', s.enfermeira_anim);
  await sleep(500); s = await P.state();
  {
    const dx = s.inimigo_x - s.x, dz = s.inimigo_z - s.z, d = Math.hypot(dx, dz);
    const ang = (yaw, vx, vz) => { const fx = -Math.sin(yaw), fz = -Math.cos(yaw); return Math.acos(Math.max(-1, Math.min(1, (fx * vx + fz * vz) / Math.hypot(vx, vz)))) * 180 / Math.PI; };
    const aE = ang(s.yaw, dx, dz), aA = ang(s.inimigo_yaw, -dx, -dz);
    // rodada 13: 0,68 m (afogado.agarrao_distancia_m), mãos dele nos ombros dela
    ok('agarrao: frente a frente a 0,68 m, sem corpos atravessados', s.agarrada && d > 0.62 && d < 0.74 && aE < 15 && aA < 15, { dist: +d.toFixed(2), enfermeira_graus: +aE.toFixed(1), afogado_graus: +aA.toFixed(1) });
    const m = s.afogado_mao || [];
    ok('agarrao: maos dele na altura dos ombros dela (bracos nao caidos)', m[1] > 1.25 && m[1] < 1.6 && m[3] < 0.3, { mao_y: m[1], mao_ate_o_eixo_dela: m[3] });
    ok('agarrao: laco agarrando sincronizado com o agarrada dela', ['agarrando', 'agarrando_loop'].includes(s.inimigo_anim) && s.agarrao_fase_dif >= 0 && s.agarrao_fase_dif < 0.06, { anim: s.inimigo_anim, fase_dif_s: s.agarrao_fase_dif, boca_graus: s.afogado_boca_graus });
    ok('agarrao: revolver nao aponta para o teto', s.cano_pitch < 0, { cano_graus: s.cano_pitch });
  }
  await P.shot(out + '/04_agarrando.png');
  const viuSoltar = P.waitFor("window.gaiolaState && !window.gaiolaState.agarrada && window.gaiolaState.enfermeira_anim === 'soltar'", 4000).then(() => true).catch(() => false);
  await viuSoltar;
  ok('soltura: enfermeira toca soltar ao se livrar', await viuSoltar, (await P.state()).enfermeira_anim);
  // a enfermeira vai para o fundo (C3, olhando de volta) e espera o afogado vir pelo corredor
  await P.cmd('vida:100;tp:0.6,9.6,0'); await sleep(300);
  await P.waitFor('window.gaiolaState && Math.hypot(window.gaiolaState.inimigo_x - 0.6, window.gaiolaState.inimigo_z - 9.6) < 4.6', 20000).catch(() => {});
  s = await P.state();
  ok('andando: visivel vindo pela C3', s.cam === 2 && s.inimigo_na_tela && chao(s), { cam: s.cam, na_tela: s.inimigo_na_tela, z: s.inimigo_z });
  await P.shot(out + '/03b_andando_C3.png');
  // atira na cabeça: mira automática, sem mexer no afogado
  await P.down('KeyK'); await sleep(250); await P.down('KeyW'); await sleep(250);
  for (let i = 0; i < 3; i++) { await P.press('Space', 80); await sleep(650); s = await P.state(); if (s.inimigo_estado === 'morto') break; }
  await P.up('KeyW'); await P.up('KeyK');
  if (s.inimigo_estado !== 'morto') { await P.down('KeyK'); await sleep(250); for (let i = 0; i < 4 && (await P.state()).inimigo_estado !== 'morto'; i++) { await P.press('Space', 80); await sleep(650); } await P.up('KeyK'); }
  await sleep(2500);
  s = await P.state();
  ok('morto: caido no chao e na tela', s.inimigo_estado === 'morto' && chao(s) && s.inimigo_na_tela, { anim: s.inimigo_anim, y: s.inimigo_y, cam: s.cam });
  await P.shot(out + '/05_morto.png');
  await sleep(4000);
  s = await P.state();
  ok('morto: continua no chao depois de 4 s', chao(s), { y: s.inimigo_y });
  await P.cmd('ps1:0'); await sleep(400); await P.shot(out + '/05b_morto_sem_ps1.png'); await P.cmd('ps1:1');
  // reiniciar a sala com R
  const sL = await P.state(); const lenteMin0 = sL.afogado_lente_min;
  ok('logo depois de um corte: afogado nunca colado na lente (2,0 m ou mais)', sL.afogado_lente_min_corte >= 2.0, { menor_m: sL.afogado_lente_min_corte });
  await P.press('KeyR'); await sleep(1500);
  s = await P.state();
  const lenteMin = lenteMin0;
  ok('R reinicia a sala', s.inimigo_estado === 'caido' && !s.chave && s.hp === 100 && chao(s), { estado: s.inimigo_estado });
  // linha que levanta perto da mala (z 8,3): andar até o fundo sem pegar a chave
  // na C3 (rodada 12a: do meio olhando para o fundo) frente = +Z
  await P.cmd('ajuda:0;titulo:0;tp:0.3,7.9,3.14'); await sleep(300);
  await P.down('KeyW'); await sleep(600); await P.up('KeyW'); await sleep(400);
  s = await P.state();
  ok('passar de z 8,3 levanta o afogado', s.afogado_acordado, { z: s.z });
  // rodada 12c: o afogado de pé nunca chegou a menos de 2,5 m (no chão) da lente ativa em toda a perseguição acima
  ok('afogado nunca se aproxima a menos de 2,5 m da lente ativa', lenteMin >= 2.5, { menor_m: lenteMin });
  R.errors = P.errors; R.bad = P.bad;
  ok('sem erros no console', P.errors.length === 0, P.errors.slice(0, 5));
} finally {
  writeFileSync(out + '/resultado_estados.json', JSON.stringify(R, null, 2));
  b.close();
}
