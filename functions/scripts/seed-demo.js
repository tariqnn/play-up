// Fills the LOCAL emulators with sample players, courts and games.
// Refuses to run against anything that is not a local emulator.
const {initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, Timestamp, FieldValue} = require('firebase-admin/firestore');
const local = (v) => /^(127\.0\.0\.1|localhost):/.test(v || '');
if (!local(process.env.FIRESTORE_EMULATOR_HOST) || !local(process.env.FIREBASE_AUTH_EMULATOR_HOST)) throw new Error('Local emulators only.');
const password = process.env.DEMO_PASSWORD;
if (!password || password.length < 12) throw new Error('Set DEMO_PASSWORD (12+ characters).');
initializeApp({projectId: 'demo-playup'});
const auth = getAuth(), db = getFirestore();
const names = ['Omar Haddad', 'Lina Saleh', 'Yazan Khoury', 'Tala Nasser', 'Zaid Odeh', 'Rand Issa', 'Karim Awad', 'Hala Daoud', 'Fares Zaben', 'Dana Qasem', 'Sami Batayneh', 'Noor Rabadi'];
const a = 'asset:assets/images/';
const day = (d, h, m = 0) => { const t = new Date(); t.setDate(t.getDate() + d); t.setHours(h, m, 0, 0); return t; };
(async () => {
  const ids = [];
  for (let i = 0; i < names.length; i++) {
    const email = `player${i + 1}@demo.test`, uid = `demo-${i + 1}`;
    try { await auth.createUser({uid, email, password, displayName: names[i], emailVerified: true}); } catch (e) { if (!/exists/.test(e.code)) throw e; }
    const xp = [1840, 2650, 2310, 1990, 1720, 1510, 1380, 1190, 960, 740, 520, 300][i];
    const data = {uid, displayName: names[i], role: 'player', permissions: [], suspended: false, setupComplete: true, isGuest: false,
      city: 'Khalda, Amman', level: 1 + Math.floor(xp / 500), rankTitle: xp > 2000 ? 'Star' : xp > 1000 ? 'Regular' : 'Rookie', xp, nextLevelXp: (1 + Math.floor(xp / 500)) * 500,
      points: 1250 - i * 60, rating: +(4.4 - i * .18).toFixed(2), reliability: 98 - i * 3, matches: 34 - i * 2, winRate: Math.round((21 - i) / (34 - i * 2) * 100), matchesScored: 34 - i * 2,
      wins: 21 - i, streakWeeks: Math.max(0, 5 - i), gender: [1, 3, 5, 7, 9, 11].includes(i) ? 'female' : 'male', birthYear: 1998 + (i % 6),
      sports: [['Basketball', 'Padel', 'Football'], ['Padel', 'Volleyball'], ['Football', 'Basketball']][i % 3],
      ratings: {Basketball: +(4.4 - i * .18).toFixed(2), Padel: +(3.6 - i * .1).toFixed(2), Football: +(3.9 - i * .12).toFixed(2)},
      privacyPreferences: {publicProfile: true, showActivity: true, allowInvites: true}, createdAt: FieldValue.serverTimestamp()};
    await db.doc(`users/${uid}`).set(data); ids.push(uid);
    await db.doc(`publicProfiles/${uid}`).set({uid, displayName: names[i], city: data.city, level: data.level, rankTitle: data.rankTitle, xp, rating: data.rating, ratings: data.ratings, reliability: data.reliability, matches: data.matches, winRate: data.winRate, sports: data.sports});
  }
  const b = db.batch();
  b.set(db.doc('academies/infinity'), {name: 'Infinity Sports Academy', status: 'active', currency: 'JOD', sports: 'Basketball • Padel • Volleyball', address: 'Khalda, Amman', latitude: 31.9994, longitude: 35.8434, featured: true, imageUrl: a + 'infinity_sports/court_3x3.jpeg', description: 'Courts and training for every level.', phone: ''});
  b.set(db.doc('academies/demo-fields'), {name: 'City Fields (sample)', status: 'active', currency: 'JOD', sports: 'Football • Tennis', address: 'Abdoun, Amman', latitude: 31.9418, longitude: 35.9296, imageUrl: a + 'sports/football_court_ball.png', description: 'Sample venue.', phone: ''});
  const court = (id, academyId, name, sport, price, img, extra = {}) => b.set(db.doc('courts/' + id), {academyId, name, sport, subtitle: sport + ' court', active: true, bookable: true, basePriceMinor: price, currency: 'JOD', address: academyId === 'infinity' ? 'Khalda, Amman' : 'Abdoun, Amman', latitude: academyId === 'infinity' ? 31.9994 : 31.9418, longitude: academyId === 'infinity' ? 35.8434 : 35.9296, imageUrl: a + img, openingHour: 8, closingHour: 24, blockedPeriods: [], maintenancePeriods: [], ...extra});
  court('infinity-fiba-5x5', 'infinity', 'Infinity 5x5 Arena', 'Basketball', 4000, 'infinity_sports/court_basketball_ac.jpeg', {indoor: true, peakPriceMinor: 5000, peakHourStart: 18, peakHourEnd: 23});
  court('infinity-fiba-3x3', 'infinity', 'Infinity 3x3 Court', 'Basketball', 2400, 'infinity_sports/court_3x3.jpeg', {indoor: false});
  court('infinity-padel', 'infinity', 'Infinity Padel', 'Padel', 2000, 'infinity_sports/court_padel.jpeg', {indoor: false});
  court('infinity-volleyball', 'infinity', 'Infinity Volleyball', 'Volleyball', 3000, 'infinity_sports/court_volleyball.jpeg', {indoor: true});
  court('demo-football', 'demo-fields', 'City Fields 5-a-side', 'Football', 3000, 'sports/football_court_ball.png', {indoor: false});
  court('demo-tennis', 'demo-fields', 'City Fields Tennis', 'Tennis', 1600, 'sports/tennis_court_ball.png', {indoor: false});
  const match = (id, title, sport, courtId, courtName, when, cap, joined, total, extra = {}) => {
    const players = joined.map((i) => ids[i]), end = new Date(+when + 36e5), full = players.length >= cap;
    const geo = {latitude: courtId.startsWith('infinity') ? 31.9994 : 31.9418, longitude: courtId.startsWith('infinity') ? 35.8434 : 35.9296};
    const ac = courtId.startsWith('infinity') ? 'infinity' : 'demo-fields';
    b.set(db.doc('matches/' + id), {title, sport, courtId, courtName, academyId: ac, hostId: players[0], hostName: names[joined[0]], hostReliability: 98 - joined[0] * 3, players, playerNames: joined.map((i) => names[i]), capacity: cap, neededPlayers: cap - players.length, status: full ? 'full' : 'open', bookingId: 'bk-' + id, startUtc: Timestamp.fromDate(when), endUtc: Timestamp.fromDate(end), skillRange: 'Intermediate', type: 'Casual', ranked: false, currency: 'JOD', totalMinor: total, waitlist: [], ...geo, createdAt: FieldValue.serverTimestamp(), ...extra});
    b.set(db.doc('bookings/bk-' + id), {userId: players[0], academyId: ac, courtId, courtName, sport, startUtc: Timestamp.fromDate(when), endUtc: Timestamp.fromDate(end), status: 'confirmed', currency: 'JOD', totalMinor: total, subtotalMinor: total, discountMinor: 0, paymentMethod: 'cash', paymentStatus: 'pending', matchmaking: true, playerCapacity: cap, participants: players, matchId: id, durationMinutes: 60, lockIds: [], createdAt: FieldValue.serverTimestamp()});
  };
  match('m1', 'Evening 5v5 run', 'Basketball', 'infinity-fiba-5x5', 'Infinity 5x5 Arena', day(1, 20), 10, [2, 4, 6, 8, 10, 1, 3], 5000, {type: 'Competitive', ranked: true});
  match('m2', 'Padel doubles', 'Padel', 'infinity-padel', 'Infinity Padel', day(1, 18, 30), 4, [5, 9, 7], 2000, {audience: 'women'});
  match('m3', '5-a-side, need a keeper', 'Football', 'demo-football', 'City Fields 5-a-side', day(2, 21), 10, [4, 6, 8, 10, 2, 0], 3000, {lookingFor: 'Goalkeeper'});
  match('m4', 'Morning 3x3', 'Basketball', 'infinity-fiba-3x3', 'Infinity 3x3 Court', day(3, 10), 6, [0, 2, 8], 2400, {skillRange: 'Open to all'});
  match('m5', 'Mixed volleyball', 'Volleyball', 'infinity-volleyball', 'Infinity Volleyball', day(3, 19), 12, [1, 3, 5, 7, 9], 3000, {skillRange: 'Open to all', audience: 'mixed'});
  match('m6', 'Late padel', 'Padel', 'infinity-padel', 'Infinity Padel', day(2, 22), 4, [1, 3, 5, 9], 2000);
  match('m7', 'Last Tuesday 3x3', 'Basketball', 'infinity-fiba-3x3', 'Infinity 3x3 Court', day(-3, 19), 6, [0, 2, 4, 6, 8, 10], 2400, {status: 'completed', ranked: true, type: 'Competitive', teamA: [ids[0], ids[4], ids[8]], teamB: [ids[2], ids[6], ids[10]], score: {teamAScore: 21, teamBScore: 17, sets: []}, scoreStatus: 'confirmed', ratingChanges: {[ids[0]]: .12, [ids[4]]: .12, [ids[8]]: .12, [ids[2]]: -.12, [ids[6]]: -.12, [ids[10]]: -.12}});
  match('m8', 'Sunday 3x3', 'Basketball', 'infinity-fiba-3x3', 'Infinity 3x3 Court', day(-1, 19), 6, [2, 0, 4, 6, 8, 10], 2400, {status: 'full', ranked: true, type: 'Competitive'});
  b.set(db.doc('matches/r1'), {title: 'Easy morning run', sport: 'Running', courtId: '', courtName: 'Al Hussein Park gate', venueNote: 'Al Hussein Park gate', activityType: 'outdoor', activityDistance: '5 km', activityNotes: 'Easy pace, everyone welcome', academyId: '', hostId: ids[1], hostName: names[1], players: [ids[1], ids[3], ids[7]], playerNames: [names[1], names[3], names[7]], capacity: 15, neededPlayers: 12, status: 'open', bookingId: null, source: 'communityActivity', communityGroupId: 'running', startUtc: Timestamp.fromDate(day(2, 7)), endUtc: Timestamp.fromDate(day(2, 8)), skillRange: 'Open to all', type: 'Casual', ranked: false, currency: 'JOD', totalMinor: 0, latitude: 31.986, longitude: 35.829, createdAt: FieldValue.serverTimestamp()});
  b.set(db.doc('events/e1'), {title: '3x3 Winter Cup', date: 'Fri 22 Jan, 5 PM', prize: 'Trophy and court time', academyId: 'infinity', location: 'Infinity Sports, Khalda', imageUrl: a + 'infinity_sports/court_3x3.jpeg', description: 'Sample event.'});
  b.set(db.doc('offers/o1'), {academyId: 'infinity', title: 'Free ball rental', partner: 'Infinity Sports', points: 300, active: true, gradient: 'green', category: 'Academy', sort: 1});
  b.set(db.doc('offers/o2'), {academyId: 'infinity', title: 'One free hour, weekdays', partner: 'Infinity Sports', points: 1200, active: true, gradient: 'purple', category: 'Academy', sort: 2});
  b.set(db.doc('notifications/n1'), {userId: ids[0], type: 'matchJoined', title: 'Fares joined your game', body: 'Morning 3x3', matchId: 'm4', read: false, createdAt: FieldValue.serverTimestamp()});
  b.set(db.doc('platformConfig/general'), {platformCommissionBps: 1000, maintenanceMode: false});
  b.set(db.doc(`friendships/${[ids[0], ids[2]].sort().join('_')}`), {members: [ids[0], ids[2]].sort(), requestedBy: ids[0], requestedTo: ids[2], status: 'accepted', createdAt: FieldValue.serverTimestamp()});
  await b.commit(); console.log('Sample data ready.');
})().catch((e) => { console.error(e); process.exitCode = 1; });
