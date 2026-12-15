// Testes das regras puras de gamificação. Rodar: npm test  (node --test, sem dependências)
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('../src/index.html', import.meta.url), 'utf8');
const m = html.match(/\/\/ <gamif-rules>([\s\S]*?)\/\/ <\/gamif-rules>/);
if (!m) throw new Error('bloco <gamif-rules> não encontrado em src/index.html');
const names = ['DEFAULT_GAMIF_CONFIG','levelFromXp','xpForLevel','xpToNext','levelProgress','ledgerTotal','isReversed','canReverse',
  'earnsAdvanceBonus','validateManualXp','levelsCrossed','avatarSrc','initialsOf','normalizeSkills','AVATAR_PARTS','DEFAULT_AVATAR','normalizeAvatarCfg','encodeAvatarCfg','parseAvatarCfg','randomAvatarCfg','avatarCfgOf','gemFor','tenureLabel','bonecoOf','encodeBoneco','keyOutGreen','alphaBounds'];
const R = new Function(m[1] + '\nreturn {' + names.join(',') + '};')();

test('curva de nível mantém a fórmula antiga (base 50)', () => {
  assert.equal(R.levelFromXp(0), 1);
  assert.equal(R.levelFromXp(49), 1);
  assert.equal(R.levelFromXp(50), 2);
  assert.equal(R.levelFromXp(199), 2);
  assert.equal(R.levelFromXp(200), 3);
  assert.equal(R.levelFromXp(450), 4);
});
test('curva é progressiva: cada nível pede mais XP que o anterior', () => {
  let prev = 0;
  for (let l = 2; l <= 20; l++) {
    const step = R.xpForLevel(l) - R.xpForLevel(l - 1);
    assert.ok(step > prev, `nível ${l}`);
    prev = step;
  }
});
test('xpToNext bate com a fórmula antiga 50*lvl^2', () => {
  const p = R.xpToNext(120);
  assert.equal(p.level, 2);
  assert.equal(p.next, 200);
  assert.equal(p.remaining, 80);
});
test('levelProgress: barra anda dentro do nível', () => {
  const a = R.levelProgress(50);   // início do nível 2 (50..200)
  assert.equal(a.pct, 0);
  const b = R.levelProgress(125);
  assert.equal(b.pct, 50);
  assert.equal(b.remaining, 75);
  assert.equal(R.levelProgress(199).pct, 99);
});
test('base configurável muda a curva', () => {
  const cfg = { levelBase: 100, xpRules: {} };
  assert.equal(R.levelFromXp(100, cfg), 2);
  assert.equal(R.levelFromXp(399, cfg), 2);
  assert.equal(R.levelFromXp(400, cfg), 3);
});
test('subir de nível: níveis cruzados', () => {
  assert.deepEqual(R.levelsCrossed(40, 60), [2]);
  assert.deepEqual(R.levelsCrossed(40, 210), [2, 3]);
  assert.deepEqual(R.levelsCrossed(60, 70), []);
});
test('regras padrão: 50 / 10 / 100', () => {
  const r = R.DEFAULT_GAMIF_CONFIG.xpRules;
  assert.equal(r.escala_presenca, 50);
  assert.equal(r.escala_antecedencia, 10);
  assert.equal(r.treinamento, 100);
});
test('ledger: soma e estorno', () => {
  const rows = [
    { id: 'a', points: 50, source: 'escala' },
    { id: 'b', points: 10, source: 'antecedencia' },
    { id: 'c', points: -50, source: 'estorno', reversesId: 'a' },
  ];
  assert.equal(R.ledgerTotal(rows), 10);
  assert.equal(R.isReversed(rows[0], rows), true);
  assert.equal(R.canReverse(rows[0], rows), false);   // já estornado
  assert.equal(R.canReverse(rows[1], rows), true);
  assert.equal(R.canReverse(rows[2], rows), false);   // estorno não se estorna
  assert.equal(R.canReverse({ id: 'z', source: 'inicial' }, rows), false);
});
test('antecedência: precisa de 1+ dia', () => {
  assert.equal(R.earnsAdvanceBonus('2026-12-20', '2026-12-19'), true);
  assert.equal(R.earnsAdvanceBonus('2026-12-20', '2026-12-20'), false);
  assert.equal(R.earnsAdvanceBonus('2026-12-20', '2026-12-10'), true);
});
test('lançamento manual: motivo obrigatório e ninguém pontua a si mesmo', () => {
  assert.match(R.validateManualXp({ points: 10, reason: '  ' }), /motivo/i);
  assert.match(R.validateManualXp({ points: 0, reason: 'x' }), /quantidade/i);
  assert.match(R.validateManualXp({ points: 5000, reason: 'x' }), /1000/);
  assert.match(R.validateManualXp({ points: 10, reason: 'x', authorId: 'u1', volunteerId: 'u1' }), /si mesmo/i);
  assert.equal(R.validateManualXp({ points: 10, reason: 'x', authorId: 'adm', volunteerId: 'u1' }), null);
  assert.equal(R.validateManualXp({ points: -10, reason: 'correção' }), null);
});
test('avatar: foto > boneco montado > iniciais', () => {
  const enc = R.encodeAvatarCfg({ skin: 2, hair: 3 });
  assert.equal(R.avatarSrc({ avatarUrl: 'https://x/y.jpg', avatarPreset: enc }), 'https://x/y.jpg');
  assert.equal(R.avatarCfgOf({ avatarUrl: 'https://x/y.jpg', avatarPreset: enc }), null);
  assert.equal(R.avatarCfgOf({ avatarPreset: enc }).hair, 3);
  assert.equal(R.avatarCfgOf({ avatarPreset: 'av03' }), null);
  assert.equal(R.avatarCfgOf({ avatarPreset: 'cfg1:{quebrado' }), null);
  assert.equal(R.avatarSrc({}), null);
  // valores fora da faixa voltam ao padrão
  const n = R.normalizeAvatarCfg({ skin: 99, hair: -1, topColor: 'x', glasses: 2 });
  assert.equal(n.skin, R.DEFAULT_AVATAR.skin); assert.equal(n.hair, R.DEFAULT_AVATAR.hair); assert.equal(n.glasses, 2);
  const rnd = R.randomAvatarCfg(() => 0.999);
  for (const k of Object.keys(R.DEFAULT_AVATAR)) assert.ok(rnd[k] >= 0);
  assert.deepEqual(R.parseAvatarCfg(R.encodeAvatarCfg(rnd)), rnd);
  assert.equal(R.initialsOf('Maria da Silva'), 'MD');
  assert.equal(R.initialsOf(''), '?');
});
test('boneco por IA: guarda a URL e recorta o fundo verde', () => {
  const v = { avatarPreset: R.encodeBoneco('https://x.supabase.co/b/1.png') };
  assert.equal(R.bonecoOf(v), 'https://x.supabase.co/b/1.png');
  assert.equal(R.avatarCfgOf(v), null);
  assert.equal(R.bonecoOf({ avatarPreset: 'img:javascript:alert(1)' }), null);
  assert.equal(R.bonecoOf({ avatarPreset: 'cfg1:{}' }), null);
  assert.equal(R.bonecoOf(null), null);
  // 2x2: verde puro, pele, verde da borda, branco
  const px = new Uint8ClampedArray([0,255,0,255, 230,180,150,255, 120,160,110,255, 255,255,255,255]);
  const frac = R.keyOutGreen(px);
  assert.equal(px[3], 0);            // fundo some
  assert.equal(px[7], 255);          // pele fica
  assert.ok(px[11] > 0 && px[11] < 255 && px[9] <= 120); // borda fica meio transparente e sem verde
  assert.equal(px[15], 255);         // branco fica
  assert.ok(frac >= 0.25 && frac <= 0.5);
  assert.deepEqual(R.alphaBounds(px, 2, 2), { x: 0, y: 0, w: 2, h: 2 });
  assert.equal(R.alphaBounds(new Uint8ClampedArray(16), 2, 2), null);
});
test('habilidades: normaliza, remove duplicadas e limita', () => {
  const out = R.normalizeSkills(['Câmera', { name: 'câmera', level: 3 }, { name: 'Edição', level: 9 }, '  ', 5]);
  assert.deepEqual(out.map(s => s.name), ['Câmera', 'Edição']);
  assert.equal(out[1].level, 5);
  assert.equal(R.normalizeSkills(Array.from({ length: 30 }, (_, i) => 'h' + i)).length, 12);
  assert.deepEqual(R.normalizeSkills(null), []);
});

// ---------- Fase 2/3 ----------
const names2 = ['buildRanking','rankingView','shiftActions','lastServedMap','inactiveVolunteers','monthKeyOf','buildEveMessage','buildAchievementMessage'];
const R2 = new Function(m[1] + '\nreturn {' + names2.join(',') + '};')();
// V('a', 'Ana', 900, extra) ou V('a', 300, extra)
const V = (id, a, b, c) => { const named = typeof a === 'string'; const extra = (named ? c : b) || {};
  return { id, name: named ? a : id.toUpperCase(), xp: named ? b : a, status: 'ativo', areas: ['video'], skills: [], rankingOptout: false, ...extra }; };
const NOW = new Date('2026-12-14T12:00:00');

test('ranking mensal soma só o mês atual, inclui estorno e ignora "inicial"', () => {
  const vols = [V('a', 'Ana', 900), V('b', 'Bia', 10), V('c', 'Caio', 10)];
  const ledger = [
    { volunteerId: 'a', points: 50, source: 'escala', createdAt: '2026-12-02T10:00:00' },
    { volunteerId: 'a', points: 900, source: 'inicial', createdAt: '2026-12-01T10:00:00' },
    { volunteerId: 'b', points: 100, source: 'escala', createdAt: '2026-12-03T10:00:00' },
    { volunteerId: 'b', points: -100, source: 'estorno', createdAt: '2026-12-04T10:00:00' },
    { volunteerId: 'c', points: 70, source: 'escala', createdAt: '2026-11-20T10:00:00' },
  ];
  const r = R2.buildRanking({ volunteers: vols, ledger, now: NOW });
  assert.deepEqual(r.map(x => x.volunteer.id), ['a']);      // b zerou, c é do mês passado
  assert.equal(r[0].points, 50);
  assert.equal(r[0].position, 1);
});
test('ranking geral usa o XP total; opt-out e inativos ficam de fora', () => {
  const vols = [V('a', 300), V('b', 500, { rankingOptout: true }), V('c', 400, { status: 'pendente' }), V('d', 100)];
  const r = R2.buildRanking({ volunteers: vols, ledger: [], period: 'all', now: NOW });
  assert.deepEqual(r.map(x => x.volunteer.id), ['a', 'd']);
});
test('ranking filtra por área', () => {
  const vols = [V('a', 300, { areas: ['video'] }), V('b', 200, { areas: ['storys'] })];
  const r = R2.buildRanking({ volunteers: vols, ledger: [], period: 'all', area: 'storys' });
  assert.deepEqual(r.map(x => x.volunteer.id), ['b']);
  assert.equal(r[0].position, 1);
});
test('rankingView mostra só o topo e a posição de quem olha — nunca os últimos', () => {
  const vols = Array.from({ length: 12 }, (_, i) => V('v' + i, 'N' + String(i).padStart(2, '0'), 1000 - i * 10));
  const list = R2.buildRanking({ volunteers: vols, ledger: [], period: 'all' });
  const v = R2.rankingView(list, 'v9', 5);
  assert.equal(v.top.length, 5);
  assert.equal(v.self.position, 10);
  assert.equal(v.selfInTop, false);
  const inTop = R2.rankingView(list, 'v1', 5);
  assert.equal(inTop.self, null);
  assert.equal(inTop.selfInTop, true);
  assert.equal(R2.rankingView(list, 'ninguem', 5).self, null);
});
test('ações da escala: antecedência, check-in no dia, troca', () => {
  const ev = (d) => ({ date: d });
  const base = { status: 'confirmado' };
  const a = R2.shiftActions({ signup: base, event: ev('2026-12-16'), today: '2026-12-14' });
  assert.equal(a.canConfirm, true); assert.equal(a.confirmEarnsBonus, true); assert.equal(a.canCheckIn, false); assert.equal(a.canSwap, true);
  const b = R2.shiftActions({ signup: base, event: ev('2026-12-14'), today: '2026-12-14' });
  assert.equal(b.canConfirm, true); assert.equal(b.confirmEarnsBonus, false); assert.equal(b.canCheckIn, true);
  const c = R2.shiftActions({ signup: { ...base, volunteerConfirmedAt: 'x', checkedInAt: 'y' }, event: ev('2026-12-14'), today: '2026-12-14' });
  assert.equal(c.canConfirm, false); assert.equal(c.canCheckIn, false);
  const d = R2.shiftActions({ signup: base, event: ev('2026-12-10'), today: '2026-12-14' });   // passou
  assert.equal(d.canConfirm, false); assert.equal(d.canSwap, false);
  const e = R2.shiftActions({ signup: { status: 'proposto' }, event: ev('2026-12-16'), today: '2026-12-14' });
  assert.equal(e.canConfirm, false);
  const f = R2.shiftActions({ signup: base, event: ev('2026-12-16'), today: '2026-12-14', hasPendingSwap: true });
  assert.equal(f.canSwap, false);
  const g = R2.shiftActions({ signup: { ...base, attendedAt: 'z' }, event: ev('2026-12-14'), today: '2026-12-14' });
  assert.equal(g.canSwap, false);
});
test('ausentes: mais tempo sem servir primeiro; nunca serviu vem antes; filtro por habilidade', () => {
  const vols = [V('a', 'Ana', 0, { skills: [{ name: 'Drone', level: 1 }] }), V('b', 'Bia', 0), V('c', 'Caio', 0), V('d', 'Dani', 0)];
  const events = [{ id: 'e1', date: '2026-10-01' }, { id: 'e2', date: '2026-12-10' }, { id: 'e3', date: '2026-11-01' }];
  const signups = [
    { volunteerId: 'a', eventId: 'e1', attendedAt: '2026-10-01T20:00:00' },
    { volunteerId: 'b', eventId: 'e2', attendedAt: '2026-12-10T20:00:00' },
    { volunteerId: 'c', eventId: 'e3', attendedAt: '2026-11-01T20:00:00' },
    { volunteerId: 'c', eventId: 'e2', status: 'confirmado' },     // sem presença: não conta
  ];
  const r = R2.inactiveVolunteers({ volunteers: vols, signups, events, today: '2026-12-14' });
  assert.deepEqual(r.map(x => x.volunteer.id), ['d', 'a', 'c']);   // d nunca; a 74d; c 43d; b serviu há 4d
  assert.equal(r[0].days, null);
  assert.equal(r[1].days, 74);
  assert.deepEqual(R2.inactiveVolunteers({ volunteers: vols, signups, events, today: '2026-12-14', skill: 'dron' }).map(x => x.volunteer.id), ['a']);
});
test('arte de conquistas e mensagens', () => {
  assert.equal(R.gemFor(1).name, 'Quartzo'); assert.equal(R.gemFor(8).name, 'Rubi'); assert.equal(R.gemFor(99).name, 'Diamante Azul');
  assert.equal(R.tenureLabel('2021-12-01', new Date('2026-12-14')), '5 anos de casa');
  assert.equal(R.tenureLabel('2026-10-01', new Date('2026-12-14')), '2 meses de casa');
  assert.equal(R.tenureLabel('2026-12-10', new Date('2026-12-14')), 'novo no time');
  assert.equal(R2.monthKeyOf(new Date('2026-03-09T10:00:00')), '2026-03');
  assert.match(R2.buildEveMessage({ title: 'Culto' }, 'Vídeo', 10), /Amanhã.*Culto.*\+10 XP/s);
  assert.match(R2.buildAchievementMessage('5 escalas servidas'), /5 escalas servidas/);
});

// ---------- Escala: modelos, sugestão automática, vagas ----------
const names3 = ['ESCALA_TEMPLATES','areasForRoles','rankCandidates','suggestLineup','openSlotsFor','missionSteps'];
const R3 = new Function(m[1] + '\nreturn {' + names3.join(',') + '};')();
const RM = { telao: { area: 'video' }, corte: { area: 'video' }, camera1: { area: 'fotografia' }, foto: { area: 'fotografia' } };

test('modelos de escala e áreas das funções', () => {
  assert.ok(R3.ESCALA_TEMPLATES.length >= 3);
  assert.deepEqual(R3.areasForRoles(['telao', 'camera1', 'corte', 'nada'], RM), ['video', 'fotografia']);
});
test('sugestão: quem pediu, disponível e há mais tempo sem servir vem primeiro; sem repetir pessoa', () => {
  const vols = [
    V('a', 'Ana', 0, { qualifiedRoles: ['telao', 'corte'] }),
    V('b', 'Bia', 0, { qualifiedRoles: ['telao'] }),
    V('c', 'Caio', 0, { qualifiedRoles: ['telao', 'corte'] }),
    V('d', 'Dani', 0, { qualifiedRoles: ['telao'], status: 'inativo' }),
  ];
  const events = [{ id: 'old', date: '2026-12-01' }, { id: 'e', date: '2026-12-20', rolesNeeded: ['telao', 'corte'] }];
  const signups = [{ volunteerId: 'a', eventId: 'old', attendedAt: 'x', status: 'confirmado' }];
  const availability = [{ volunteerId: 'a', day: '2026-12-20' }];
  const r = R3.rankCandidates({ role: 'telao', event: events[1], volunteers: vols, signups, events, availability, today: '2026-12-14' });
  assert.deepEqual(r.map(x => x.volunteer.id), ['a', 'b', 'c']);   // a disponível; b e c nunca serviram (empate por nome)
  assert.equal(r[0].available, true);
  assert.equal(r[0].daysSince, 13);
  const withWish = [...signups, { volunteerId: 'c', eventId: 'e', role: 'telao', status: 'proposto' }];
  assert.equal(R3.rankCandidates({ role: 'telao', event: events[1], volunteers: vols, signups: withWish, events, availability, today: '2026-12-14' })[0].volunteer.id, 'c');
  const s = R3.suggestLineup({ event: events[1], volunteers: vols, signups, events, availability, today: '2026-12-14' });
  assert.deepEqual(s, [{ role: 'telao', volunteerId: 'a' }, { role: 'corte', volunteerId: 'c' }]);
  // posto já preenchido não é sugerido de novo
  const filled = [...signups, { volunteerId: 'b', eventId: 'e', role: 'telao', status: 'confirmado' }];
  assert.deepEqual(R3.suggestLineup({ event: events[1], volunteers: vols, signups: filled, events, availability, today: '2026-12-14' }), [{ role: 'corte', volunteerId: 'a' }]);
});
test('vagas abertas: só funções habilitadas, sem posto ocupado, marca pedido', () => {
  const me = V('a', 'Ana', 0, { qualifiedRoles: ['telao', 'corte'] });
  const events = [
    { id: 'e1', date: '2026-12-20', rolesNeeded: ['telao', 'corte', 'camera1'] },
    { id: 'e2', date: '2026-12-10', rolesNeeded: ['telao'] },
    { id: 'e3', date: '2026-12-21', rolesNeeded: ['telao'] },
  ];
  const signups = [
    { volunteerId: 'z', eventId: 'e1', role: 'telao', status: 'confirmado' },
    { volunteerId: 'a', eventId: 'e1', role: 'corte', status: 'proposto' },
    { volunteerId: 'a', eventId: 'e3', role: 'outra', status: 'confirmado' },
  ];
  const r = R3.openSlotsFor({ volunteer: me, events, signups, today: '2026-12-14' });
  assert.deepEqual(r.map(x => [x.event.id, x.role, x.requested]), [['e1', 'corte', true]]);
});
test('etapas da missão', () => {
  assert.equal(R3.missionSteps({ status: 'confirmado' }).doneCount, 1);
  assert.equal(R3.missionSteps({ status: 'confirmado', volunteerConfirmedAt: 'x', checkedInAt: 'y', attendedAt: 'z' }).pct, 100);
});

test('personagem montado: salva e lê com segurança', () => {
  const R4 = new Function(m[1] + '\nreturn { parseToon, encodeToon, toonOf, DEFAULT_TOON };')();
  const enc = R4.encodeToon({ ...R4.DEFAULT_TOON, top: 'fro', facialHair: 'beardLight' });
  assert.ok(enc.startsWith('av2:'));
  const back = R4.toonOf({ avatarPreset: enc });
  assert.equal(back.top, 'fro'); assert.equal(back.facialHair, 'beardLight'); assert.equal(back.mouth, 'smile');
  assert.equal(R4.toonOf({ avatarPreset: enc, avatarUrl: 'https://x/y.png' }), null);   // foto tem prioridade
  assert.equal(R4.parseToon('av2:{"top":"<script>"}').top, R4.DEFAULT_TOON.top);          // valor estranho é ignorado
  assert.equal(R4.parseToon('av2:nope'), null);
  assert.equal(R4.parseToon('cfg1:{}'), null);
});
