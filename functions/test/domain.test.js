const test = require("node:test");
const assert = require("node:assert/strict");
const {rateTeams, isFairSplit, audienceAllows, matchOutcome, calculateTotal, calculateSettlement, overlaps, assertTransition, calculateEffectiveHourlyRate, calculateRatingDelta, calculateNextReliability, canHostExternalMatches, hostedGameDetails, canPublishPublicProfile, userBlockDocumentId} = require("../lib/domain.js");
const {buildAuthEmail, playUpActionLink} = require("../lib/auth-email.js");

test("public profiles exclude guests, demo accounts, test names, and private users", () => {
  assert.equal(canPublishPublicProfile({role: "player", displayName: "Tariq"}), true);
  for (const flag of ["isGuest", "isDemo", "isTest", "suspended"]) {
    assert.equal(canPublishPublicProfile({role: "player", displayName: "Player One", [flag]: true}), false);
  }
  for (const displayName of ["", "Player", "Guest Player", "UAT Player", "Demo Athlete", "Test Player"]) {
    assert.equal(canPublishPublicProfile({role: "player", displayName}), false);
  }
  assert.equal(canPublishPublicProfile({role: "player", displayName: "Sam Player"}), true);
  assert.equal(canPublishPublicProfile({role: "player", displayName: "Private Player", privacyPreferences: {publicProfile: false}}), false);
  assert.equal(canPublishPublicProfile({role: "player", displayName: "Test account", email: "player@playup-demo.test"}), false);
});

test("only authorized platform accounts can host external matches", () => {
  assert.equal(canHostExternalMatches({role: "superAdmin", permissions: []}), true);
  assert.equal(canHostExternalMatches({role: "platformAdmin", permissions: ["matchmaking.manage"]}), true);
  assert.equal(canHostExternalMatches({role: "academyOwner", permissions: ["academy.bookings.manage"]}), false);
  assert.equal(canHostExternalMatches({role: "player", permissions: []}), false);
});

test("user block document IDs are symmetric and collision resistant for pair ordering", () => {
  assert.equal(userBlockDocumentId("player_a", "player-b"), userBlockDocumentId("player-b", "player_a"));
  assert.notEqual(userBlockDocumentId("player_a", "player-b"), userBlockDocumentId("player", "a_player-b"));
});

test("server calculates percentage discounts in minor units", () => {
  assert.deepEqual(calculateTotal({basePriceMinor: 12000, durationMinutes: 90, discountType: "percentage", discountValue: 10}), {subtotalMinor: 18000, discountMinor: 1800, totalMinor: 16200});
});

test("fixed discount cannot make total negative", () => {
  assert.equal(calculateTotal({basePriceMinor: 1000, durationMinutes: 60, discountType: "fixed", discountValue: 5000}).totalMinor, 0);
});

test("overlap uses half-open intervals", () => {
  const hour = 3_600_000;
  const start = new Date(0);
  assert.equal(overlaps(start, new Date(hour), new Date(hour), new Date(hour * 2)), false);
  assert.equal(overlaps(start, new Date(hour * 2), new Date(hour), new Date(hour * 3)), true);
});

test("terminal booking statuses cannot reopen", () => {
  assert.throws(() => assertTransition("cancelled", "confirmed"));
  assert.doesNotThrow(() => assertTransition("confirmed", "checkedIn"));
});

test("PlayUp auth emails embed the logo inline with a text fallback", () => {
  const email = buildAuthEmail("resetPassword", "https://play-up.fit/auth/action?mode=resetPassword&token=unit-test");
  assert.equal(email.subject, "Reset your PlayUp password");
  assert.match(email.html, /bgcolor="#10231b"/);
  assert.match(email.html, /src="cid:playup-logo"/);
  assert.match(email.html, /alt="PlayUp"/);
  assert.match(email.html, /<span[^>]*>PlayUp<\/span>/);
  assert.match(email.html, /#22e879/);
  assert.doesNotMatch(email.html, /Â·/);
  assert.match(email.text, /Reset password: https:\/\/play-up\.fit\/auth\/action/);
});

test("PlayUp auth actions use the branded action page and retain Firebase parameters", () => {
  const link = playUpActionLink(
    "https://sports-app-257a0.firebaseapp.com/__/auth/action?mode=resetPassword&oobCode=unit-code&apiKey=unit-api-key",
    "resetPassword",
  );
  const actionUrl = new URL(link);
  assert.equal(actionUrl.origin, "https://play-up.fit");
  assert.equal(actionUrl.pathname, "/auth/action");
  assert.equal(actionUrl.searchParams.get("mode"), "resetPassword");
  assert.equal(actionUrl.searchParams.get("oobCode"), "unit-code");
  assert.equal(actionUrl.searchParams.get("apiKey"), "unit-api-key");
});

test("cash settlement snapshots platform commission in minor units", () => {
  assert.deepEqual(calculateSettlement(12_345, 1_250), {
    grossMinor: 12_345,
    platformCommissionBps: 1_250,
    platformCommissionMinor: 1_543,
    academyNetMinor: 10_802,
  });
  assert.throws(() => calculateSettlement(1000, 10_001));
});

test("peak pricing applies during configured peak hours", () => {
  const peakDate = new Date("2026-06-01T19:00:00Z");
  const offPeakDate = new Date("2026-06-01T10:00:00Z");
  const config = { peakHourStart: 18, peakHourEnd: 23, peakPriceMinor: 2500 };
  const peakResult = calculateEffectiveHourlyRate(1500, peakDate, config);
  assert.equal(peakResult.hourlyRateMinor, 2500);
  assert.equal(peakResult.isPeak, true);

  const offPeakResult = calculateEffectiveHourlyRate(1500, offPeakDate, config);
  assert.equal(offPeakResult.hourlyRateMinor, 1500);
  assert.equal(offPeakResult.isPeak, false);
});

test("reliability calculation increments on completion and penalizes cancellation", () => {
  assert.equal(calculateNextReliability(98, "completed"), 100);
  assert.equal(calculateNextReliability(100, "lateCancel"), 85);
  assert.equal(calculateNextReliability(20, "noShow"), 0);
});

test("rating delta computes dynamic Elo changes", () => {
  const { aDelta, bDelta } = calculateRatingDelta(3.0, 3.0, true);
  assert.ok(aDelta > 0, "Winner should gain rating");
  assert.ok(bDelta < 0, "Loser should lose rating");
  assert.equal(Number((aDelta + bDelta).toFixed(2)), 0);
});

test("peak prices follow the clock in Amman, not the server", () => {
  const config = {peakHourStart: 18, peakHourEnd: 23, peakPriceMinor: 5000};
  // 16:00 UTC is 19:00 in Amman.
  assert.deepEqual(calculateEffectiveHourlyRate(4000, new Date("2027-01-08T16:00:00Z"), config), {hourlyRateMinor: 5000, isPeak: true});
  // 20:30 UTC is 23:30 in Amman, after peak.
  assert.deepEqual(calculateEffectiveHourlyRate(4000, new Date("2027-01-08T20:30:00Z"), config), {hourlyRateMinor: 4000, isPeak: false});
});

test("a confirmed result moves every player, and an upset moves them more", () => {
  const even = rateTeams([{id: "a", rating: 3}, {id: "b", rating: 3}], [{id: "c", rating: 3}, {id: "d", rating: 3}], 21, 15);
  assert.equal(Object.keys(even).length, 4);
  assert.equal(even.a.delta, 0.15); assert.equal(even.d.delta, -0.15);
  const upset = rateTeams([{id: "a", rating: 2}], [{id: "b", rating: 5}], 5, 3);
  assert.ok(upset.a.delta > even.a.delta);
  const draw = rateTeams([{id: "a", rating: 3}], [{id: "b", rating: 3}], 2, 2);
  assert.equal(draw.a.delta, 0);
  const capped = rateTeams([{id: "a", rating: 7}], [{id: "b", rating: 1}], 9, 0);
  assert.equal(capped.a.rating, 7); assert.equal(capped.b.rating, 1);
  assert.equal(rateTeams([{id: "new", rating: 0}], [{id: "b", rating: 0}], 1, 0).new.rating, 2.65);
  assert.equal(matchOutcome(1, 1), 0.5);
});

test("teams must hold every player once, in even numbers", () => {
  assert.equal(isFairSplit(["a", "b", "c", "d"], ["a", "b"], ["c", "d"]), true);
  assert.equal(isFairSplit(["a", "b", "c"], ["a", "b"], ["c"]), true);
  assert.equal(isFairSplit(["a", "b", "c", "d"], ["a", "b", "c"], ["d"]), false);
  assert.equal(isFairSplit(["a", "b", "c", "d"], ["a", "b"], ["b", "d"]), false);
  assert.equal(isFairSplit(["a", "b"], ["a"], ["x"]), false);
  assert.equal(isFairSplit(["a"], ["a"], []), false);
});

test("women-only games are limited to women", () => {
  assert.equal(audienceAllows("women", "female"), true);
  assert.equal(audienceAllows("women", "male"), false);
  assert.equal(audienceAllows("women", undefined), false);
  assert.equal(audienceAllows("everyone", undefined), true);
  assert.equal(audienceAllows(undefined, undefined), true);
});

test("notification titles have an Arabic version and keep the player's name", () => {
  const {arabicTitle} = require("../lib/arabic.js");
  assert.equal(arabicTitle("Result confirmed"), "تأكدت النتيجة");
  assert.equal(arabicTitle("Omar joined your game"), "Omar دخل مباراتك");
  assert.equal(arabicTitle("New cash booking for Court 1"), "حجز جديد على Court 1");
  assert.equal(arabicTitle("Something else"), "Something else");
});

test("a game at the organiser's own place needs sensible details", () => {
  assert.deepEqual(hostedGameDetails({priceMinor: 500, durationMinutes: 90, hostPlays: false, phone: "079 555-1234"}),
    {priceMinor: 500, durationMinutes: 90, hostPlays: false, phone: "0795551234"});
  assert.deepEqual(hostedGameDetails(undefined), {priceMinor: 0, durationMinutes: 60, hostPlays: true, phone: ""});
  for (const bad of [{priceMinor: -1}, {priceMinor: 10.5}, {priceMinor: 20000}, {durationMinutes: 45}, {durationMinutes: 600}, {phone: "12"}, {phone: "call me"}]) {
    assert.equal(typeof hostedGameDetails(bad), "string");
  }
});

test("only people who played at a court can rate it", () => {
  const {playedAt} = require("../lib/domain.js");
  const now = new Date("2027-01-02T12:00:00Z");
  const game = (status, start, courtId = "c1") => ({courtId, status, startUtc: {toDate: () => new Date(start)}});
  assert.equal(playedAt(game("completed", "2027-01-01T18:00:00Z"), "c1", now), true);
  assert.equal(playedAt(game("started", "2027-01-02T11:00:00Z"), "c1", now), true);
  assert.equal(playedAt(game("completed", "2027-01-01T18:00:00Z", "c2"), "c1", now), false);
  assert.equal(playedAt(game("cancelled", "2027-01-01T18:00:00Z"), "c1", now), false);
  assert.equal(playedAt(game("confirmed", "2027-01-03T18:00:00Z"), "c1", now), false);
  assert.equal(playedAt({courtId: "c1", status: "completed"}, "c1", now), false);
});
