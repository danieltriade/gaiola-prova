// Som: nada antes do primeiro clique/tecla; depois ambiente + bolero no rádio;
// ao pegar a chave o rádio corta e entra o estinger; passos, tiro e agarrão tocam.
// Uso: node t_som.mjs <url>
import { launch, page, sleep } from './cdp.mjs';
import { writeFileSync } from 'node:fs';
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const R = { url, checks: {} };
const ok = (k, v, info) => { R.checks[k] = { ok: !!v, info }; console.log((v ? 'OK   ' : 'FALHA') + ' ' + k + (info !== undefined ? ' ' + JSON.stringify(info) : '')); };
const has = (s, n) => (s.sons || []).some((x) => x.startsWith(n));
const b = await launch();
try {
  const P = await page(b);
  const errs = [];
  P.on && P.on('error', (e) => errs.push(e));
  await P.goto(url);
  await P.waitFor('window.gaiolaState && window.gaiolaState.sala', 90000);
  await sleep(1500);
  let s = await P.state();
  ok('sem som antes do primeiro clique/tecla', !s.som && s.radio === '' && s.ambiente === '', { som: s.som, radio: s.radio });
  await P.click(480, 360); await sleep(1200);
  s = await P.state();
  ok('primeiro clique liga: ambiente e bolero no radio (3D)', s.som && s.ambiente === 'amb_salao_redes_loop' && s.radio === 'radio_bolero_loop_mono' && s.som_ouvido, { ambiente: s.ambiente, radio: s.radio, ouvido: s.som_ouvido });
  ok('rede do afogado rangendo e afogado pingando', has(s, 'amb_rede_rangendo_loop') && has(s, 'afo_pingar_loop'), s.sons);
  await P.cmd('ajuda:0;titulo:0');
  await P.cmd('tp:0.3,2.0,3.14'); await sleep(300);
  await P.down('KeyW'); await sleep(1500); await P.up('KeyW'); await sleep(300);
  s = await P.state();
  ok('passos da enfermeira', has(s, 'enf_passo_andar'), s.sons);
  await P.cmd('tp:1.0,7.3,-1.57'); await sleep(400);
  await P.press('KeyE'); await sleep(600);
  s = await P.state();
  ok('mala: abre e pega o item', has(s, 'obj_mala_abre') && has(s, 'enf_pegar_item'), s.sons);
  ok('radio ainda toca antes do afogado levantar', s.radio === 'radio_bolero_loop_mono', s.radio);
  await P.press('KeyE'); await sleep(500);
  s = await P.state();
  ok('afogado levanta: radio corta, estinger e levantar', s.afogado_acordado && s.radio !== 'radio_bolero_loop_mono' && has(s, 'radio_desligar') && has(s, 'estinger_afogado_levanta') && has(s, 'afo_levantar'), { radio: s.radio, sons: s.sons });
  await sleep(3000);
  s = await P.state();
  ok('respiracao e passos molhados do afogado', has(s, 'afo_respiracao_loop') && has(s, 'afo_passo_molhado'), s.sons);
  ok('radio nao religa', s.radio === '', s.radio);
  await P.cmd('vida:100');
  await P.waitFor('window.gaiolaState && window.gaiolaState.agarrada', 15000).catch(() => {});
  s = await P.state();
  ok('agarrao toca', has(s, 'afo_agarrao'), s.sons);
  for (let i = 0; i < 6; i++) { await P.press('KeyE', 60); await sleep(60); }
  await sleep(300); await P.cmd('congelar:1;tp:0.3,2.0,3.14'); await sleep(500);
  await P.down('KeyK'); await sleep(300); await P.press('Space', 80); await sleep(400); await P.up('KeyK');
  s = await P.state();
  ok('tiro toca', has(s, 'enf_revolver_tiro'), s.sons);
  await P.cmd('recomecar'); await sleep(1500);
  s = await P.state();
  ok('recomecar (R) religa o bolero', s.radio === 'radio_bolero_loop_mono' && !s.afogado_acordado, s.radio);
} catch (e) { ok('sem excecao', false, String(e)); }
finally { writeFileSync('/tmp/t_som.json', JSON.stringify(R, null, 1)); await b.close(); }
