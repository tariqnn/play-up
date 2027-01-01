// End-to-end check of the game features against the LOCAL emulators.
const assert = require('node:assert/strict');
const {initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
if (!/^(127\.0\.0\.1|localhost):/.test(process.env.FIRESTORE_EMULATOR_HOST || '')) throw new Error('Local emulators only.');
initializeApp({projectId: 'demo-playup'}); const db = getFirestore();
const tokens = {};
async function call(n, name, data) {
  if (!tokens[n]) {
    const r = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=local', {method: 'POST', headers: {'content-type': 'application/json'}, body: JSON.stringify({email: `player${n}@demo.test`, password: process.env.DEMO_PASSWORD, returnSecureToken: true})});
    tokens[n] = (await r.json()).idToken;
  }
  const r = await fetch(`http://127.0.0.1:5001/demo-playup/me-central1/${name}`, {method: 'POST', headers: {'content-type': 'application/json', authorization: `Bearer ${tokens[n]}`}, body: JSON.stringify({data})});
  const j = await r.json(); if (j.error) throw new Error(j.error.message); return j.result;
}
let n = 0; const ok = (t) => console.log(`ok ${++n} ${t}`);
const no = async (p, re, t) => { await assert.rejects(p, re); ok(t); };
const get = async (p) => (await db.doc(p).get()).data();
(async () => {
  const old = await db.collection('notifications').get(); await Promise.all(old.docs.map((d) => d.ref.delete()));
  // What an earlier run of this check left behind.
  const again = await db.collection('matches').where('title', '==', 'Rematch').get();
  for (const d of again.docs) { if (d.data().bookingId) await db.doc('bookings/' + d.data().bookingId).delete(); await d.ref.delete(); }
  const locks = await db.collection('bookingLocks').get();
  await Promise.all(locks.docs.filter((d) => d.id.startsWith('infinity-fiba-5x5_')).map((d) => d.ref.delete()));
  await no(call(1, 'joinMatch', {matchId: 'm2'}), /women only/, 'a man cannot join a women-only game');
  await call(2, 'joinMatch', {matchId: 'm2'}); let m = await get('matches/m2');
  assert.equal(m.status, 'full'); ok('a woman can, and the game becomes full');
  await no(call(4, 'joinMatch', {matchId: 'm2'}), /not open/, 'nobody can join a full game');
  await call(1, 'joinMatch', {matchId: 'r1'}); assert.ok((await get('matches/r1')).players.includes('demo-1')); ok('a run without a court can be joined');
  await call(1, 'leaveMatch', {matchId: 'r1'}); assert.ok(!(await get('matches/r1')).players.includes('demo-1')); ok('and left');
  await no(call(1, 'cancelOutsideMatch', {matchId: 'r1'}), /host/, 'only the host can cancel a run');
  await call(1, 'setWaitlist', {matchId: 'm6', waiting: true}); assert.deepEqual((await get('matches/m6')).waitlist, ['demo-1']); ok('waiting list: added');
  await call(4, 'leaveMatch', {matchId: 'm6'});
  const note = await db.collection('notifications').where('userId', '==', 'demo-1').where('type', '==', 'spotOpened').get();
  assert.equal(note.size, 1); ok('waiting player is told when a spot opens');
  await call(1, 'joinMatch', {matchId: 'm6'}); m = await get('matches/m6'); assert.deepEqual(m.waitlist, []); assert.equal(m.status, 'full'); ok('joins, and leaves the waiting list');
  const A = ['demo-3', 'demo-5', 'demo-9'], B = ['demo-1', 'demo-7', 'demo-11'];
  await no(call(1, 'submitMatchScore', {matchId: 'm8', teamAScore: 1, teamBScore: 0}), /two teams/, 'no score before teams');
  await no(call(1, 'setMatchTeams', {matchId: 'm8', teamA: A, teamB: B}), /host/, 'only the host picks teams');
  await no(call(3, 'setMatchTeams', {matchId: 'm8', teamA: A, teamB: ['demo-1']}), /every player/, 'teams must be complete');
  await call(3, 'setMatchTeams', {matchId: 'm8', teamA: A, teamB: B}); ok('host picks teams');
  await no(call(1, 'submitMatchScore', {matchId: 'm4', teamAScore: 1, teamBScore: 0}), /started/, 'no score before the game starts');
  await call(3, 'submitMatchScore', {matchId: 'm8', teamAScore: 15, teamBScore: 21}); ok('score sent');
  await no(call(3, 'confirmMatchScore', {matchId: 'm8', accept: true}), /other team/, 'nobody confirms their own score');
  await no(call(5, 'confirmMatchScore', {matchId: 'm8', accept: true}), /other team/, 'nor can a teammate');
  const before = await get('users/demo-1'); await call(1, 'confirmMatchScore', {matchId: 'm8', accept: true});
  const after = await get('users/demo-1'); m = await get('matches/m8');
  assert.equal(m.scoreStatus, 'confirmed'); assert.ok(after.ratings.Basketball > before.ratings.Basketball); assert.equal(after.ratings.Padel, before.ratings.Padel); assert.equal(after.points, before.points + 40);
  assert.equal(Object.keys(m.ratingChanges).length, 6); ok('result moves all six players, in that sport only');
  await no(call(1, 'confirmMatchScore', {matchId: 'm8', accept: true}), /waiting/, 'a result counts once');
  await call(1, 'voteMvp', {matchId: 'm8', playerId: 'demo-7'}); await no(call(1, 'voteMvp', {matchId: 'm8', playerId: 'demo-9'}), /already/, 'one MVP vote each');
  await no(call(1, 'voteMvp', {matchId: 'm7', playerId: 'demo-1'}), /another/, 'not for yourself');
  const t = new Date(); t.setDate(t.getDate() + 5); t.setUTCHours(17, 0, 0, 0);
  const made = await call(1, 'createMatch', {title: 'Rematch', sport: 'Basketball', courtId: 'infinity-fiba-5x5', startUtc: t.toISOString(), capacity: 6, skill: 'Intermediate', type: 'Competitive', lookingFor: 'Center', rematchOf: 'm7'});
  m = await get('matches/' + made.matchId); assert.equal(m.totalMinor, 5000); assert.equal(m.lookingFor, 'Center'); ok('evening game charges the evening price');
  assert.equal((await db.collection('notifications').where('type', '==', 'rematch').get()).size, 5); ok('rematch tells the five other players');
  await no(call(1, 'createMatch', {title: 'x', sport: 'Basketball', courtId: 'infinity-fiba-3x3', startUtc: new Date(+t + 864e5).toISOString(), capacity: 6, skill: 'Any', audience: 'women'}), /women/, 'a man cannot host women-only');
  await call(1, 'reportCliqTransfer', {bookingId: made.bookingId, reference: 'TEST1'}); const b = await get('bookings/' + made.bookingId);
  assert.equal(b.paymentStatus, 'pending'); assert.equal(b.cliqReport.reference, 'TEST1'); ok('a CliQ report does not mark the booking as paid');
  await no(call(2, 'reportCliqTransfer', {bookingId: made.bookingId}), /who booked/, 'only the booker can report it');
  console.log('ALL PASSED', n);
})().catch((e) => { console.error('FAILED', e.message); process.exitCode = 1; });
