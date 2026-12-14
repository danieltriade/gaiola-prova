// Prints da rodada 12c. Uso: node p_rodada12c.mjs <url> <pasta>
import { launch, page, sleep } from './cdp.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const url = process.argv[2]; const out = process.argv[3]; mkdirSync(out, { recursive: true });
const info = {};
const b = await launch();
try {
  const P = await page(b);
  await P.goto(url);
  await P.waitFor('window.gaiolaState && window.gaiolaState.sala', 90000);
  await P.click(480, 360); await sleep(1500);
  await P.cmd('ajuda:0;titulo:0;tp:0.3,2.0,3.14'); await sleep(1500);
  await P.shot(out + '/c1.png'); info.c1 = await P.state();
  // vão fechado: tenta entrar entre as redes e o guarda-corpo (x -2,7) na C2
  await P.cmd('tp:-2.7,5.3,3.14'); await sleep(800);
  const s = await P.state(); info.vao = { pedido: [-2.7, 5.3], ficou: [s.x, s.z], cam: s.cam };
  await P.down('KeyA'); await sleep(900); await P.up('KeyA'); await sleep(400);
  const s2 = await P.state(); info.vao.depois_de_andar_para_o_guarda_corpo = [s2.x, s2.z];
  await P.shot(out + '/vao_redes_fechado.png');
  // afogado andando sob a C1 antiga (z 7,8): pega a chave, volta para a entrada
  await P.cmd('vida:999;tp:1.0,7.3,-1.57'); await sleep(400);
  await P.press('KeyE'); await sleep(500); await P.press('KeyE'); await sleep(3000);
  await P.cmd('tp:0.3,1.6,0'); await sleep(1800);
  info.afogado_c1 = await P.state(); await P.shot(out + '/afogado_andando_na_c1.png');
  await sleep(1200); info.afogado_c1b = await P.state(); await P.shot(out + '/afogado_andando_na_c1_b.png');
  // afogado de perto sob o tubo 1 (z 2,8), visto pela C2 (ela no meio do convés)
  await P.cmd('vida:999;tp:0.2,4.6,3.14'); await sleep(600);
  await P.cmd('inimigo:0.0,2.85,3.14;congelar:1'); await sleep(800);
  info.tubo = await P.state(); await P.shot(out + '/afogado_de_perto_sob_tubo.png');
  await P.cmd('congelar:0;recomecar'); await sleep(1500);
  await P.cmd('ajuda:0;titulo:0;sala:sala2'); await sleep(1500);
  await P.cmd('tp:0.9,13.4,3.14'); await sleep(1200);
  info.enf2 = await P.state(); await P.shot(out + '/enfermaria_2.png');
  await P.cmd('tp:1.8,11.9,0'); await sleep(1200);
  info.enf1 = await P.state(); await P.shot(out + '/enfermaria_1_porta_encostada.png');
} finally {
  const pick = (s) => s && ({ cam: s.cam, x: s.x, z: s.z, ix: s.inimigo_x, iz: s.inimigo_z, est: s.inimigo_estado, tela: s.inimigo_na_tela, lente: s.inimigo_dist_lente, peito: s.cam_dist_peito });
  writeFileSync(out + '/info.json', JSON.stringify(Object.fromEntries(Object.entries(info).map(([k, v]) => [k, v && v.hp !== undefined ? pick(v) : v])), null, 1));
  await b.close();
}
