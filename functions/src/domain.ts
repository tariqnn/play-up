import {createHash} from "node:crypto";

export type PricingInput = {
  basePriceMinor: number;
  durationMinutes: number;
  discountType?: "percentage" | "fixed";
  discountValue?: number;
};

export function userBlockDocumentId(firstUserId: string, secondUserId: string): string {
  const pair = [firstUserId.trim(), secondUserId.trim()].sort();
  return createHash("sha256").update(`${pair[0]}\u0000${pair[1]}`).digest("hex");
}

export function canPublishPublicProfile(data: Record<string, unknown> | undefined): boolean {
  if (!data || data.role !== "player" || data.isTest === true || data.isDemo === true ||
      data.isGuest === true || data.suspended === true || data.publicProfile === false) {
    return false;
  }
  const privacy = data.privacyPreferences;
  if (privacy && typeof privacy === "object" && !Array.isArray(privacy) &&
      (privacy as Record<string, unknown>).publicProfile === false) {
    return false;
  }
  const displayName = typeof data.displayName === "string" ? data.displayName.trim() : "";
  const normalizedName = displayName.toLowerCase();
  if (!displayName || ["player", "guest player"].includes(normalizedName) ||
      /\b(uat|demo|test|sample|dummy|placeholder)\b/i.test(displayName)) {
    return false;
  }
  const email = typeof data.email === "string" ? data.email.trim().toLowerCase() : "";
  return !/@(uat\.invalid|playup\.test|playup-demo\.test)$/.test(email) &&
    !/\b(uat|demo|test|sample)\b/.test(email);
}

export function canHostExternalMatches(data: Record<string, unknown>): boolean {
  const permissions = Array.isArray(data.permissions) ? data.permissions : [];
  return data.role === "superAdmin" || permissions.includes("matchmaking.manage");
}

/** What an organiser adds for a game at their own place, or the sentence that says what is wrong. */
export function hostedGameDetails(data: Record<string, unknown> | undefined):
  {priceMinor: number; durationMinutes: number; hostPlays: boolean; phone: string} | string {
  const priceMinor = Number(data?.priceMinor ?? 0);
  if (!Number.isInteger(priceMinor) || priceMinor < 0 || priceMinor > 10_000) return "The price must be between 0 and 100 JOD.";
  const durationMinutes = Number(data?.durationMinutes ?? 60);
  if (!Number.isInteger(durationMinutes) || durationMinutes < 30 || durationMinutes > 300 || durationMinutes % 30 !== 0) {
    return "The game must last between 30 minutes and 5 hours.";
  }
  const phone = typeof data?.phone === "string" ? data.phone.replace(/[\s()-]/g, "") : "";
  if (phone && !/^\+?\d{9,15}$/.test(phone)) return "Write a correct phone number.";
  return {priceMinor, durationMinutes, hostPlays: data?.hostPlays !== false, phone};
}

export function calculateTotal(input: PricingInput): {
  subtotalMinor: number;
  discountMinor: number;
  totalMinor: number;
} {
  if (!Number.isInteger(input.basePriceMinor) || input.basePriceMinor < 0) {
    throw new Error("Invalid base price");
  }
  if (!Number.isInteger(input.durationMinutes) || input.durationMinutes <= 0 || input.durationMinutes > 480) {
    throw new Error("Invalid duration");
  }
  const subtotalMinor = Math.round(input.basePriceMinor * input.durationMinutes / 60);
  let discountMinor = 0;
  if (input.discountType === "percentage") {
    const value = input.discountValue ?? 0;
    if (value < 0 || value > 100) throw new Error("Invalid percentage discount");
    discountMinor = Math.round(subtotalMinor * value / 100);
  } else if (input.discountType === "fixed") {
    const value = input.discountValue ?? 0;
    if (value < 0) throw new Error("Invalid fixed discount");
    discountMinor = Math.min(subtotalMinor, Math.round(value));
  }
  return {subtotalMinor, discountMinor, totalMinor: subtotalMinor - discountMinor};
}

export function calculateSettlement(totalMinor: number, commissionBps: number): {
  grossMinor: number;
  platformCommissionBps: number;
  platformCommissionMinor: number;
  academyNetMinor: number;
} {
  if (!Number.isInteger(totalMinor) || totalMinor < 0) {
    throw new Error("Invalid settlement total");
  }
  if (!Number.isInteger(commissionBps) || commissionBps < 0 || commissionBps > 10_000) {
    throw new Error("Invalid commission rate");
  }
  const platformCommissionMinor = Math.round(totalMinor * commissionBps / 10_000);
  return {
    grossMinor: totalMinor,
    platformCommissionBps: commissionBps,
    platformCommissionMinor,
    academyNetMinor: totalMinor - platformCommissionMinor,
  };
}

export function overlaps(aStart: Date, aEnd: Date, bStart: Date, bEnd: Date): boolean {
  return aStart < bEnd && aEnd > bStart;
}

export function assertTransition(from: string, to: string): void {
  const allowed: Record<string, string[]> = {
    pending: ["confirmed", "cancelled"],
    confirmed: ["checkedIn", "cancelled"],
    checkedIn: ["completed"],
    completed: [],
    cancelled: [],
  };
  if (!allowed[from]?.includes(to)) throw new Error(`Invalid booking transition: ${from} -> ${to}`);
}

export type PeakPricingConfig = {
  peakHourStart?: number;
  peakHourEnd?: number;
  peakPriceMinor?: number;
};

export function calculateEffectiveHourlyRate(
  basePriceMinor: number,
  start: Date,
  config?: PeakPricingConfig,
  timeZone = "Asia/Amman",
): { hourlyRateMinor: number; isPeak: boolean } {
  if (
    config &&
    typeof config.peakHourStart === "number" &&
    typeof config.peakHourEnd === "number" &&
    typeof config.peakPriceMinor === "number" &&
    config.peakPriceMinor > 0
  ) {
    // Peak hours are written in the venue's own time, never the server's.
    const hour = Number(new Intl.DateTimeFormat("en-GB", {timeZone, hour: "2-digit", hourCycle: "h23"}).format(start));
    const isPeak = hour >= config.peakHourStart && hour < config.peakHourEnd;
    if (isPeak) {
      return { hourlyRateMinor: config.peakPriceMinor, isPeak: true };
    }
  }
  return { hourlyRateMinor: basePriceMinor, isPeak: false };
}

export function calculateRatingDelta(
  teamARating: number,
  teamBRating: number,
  teamAWon: boolean,
): { aDelta: number; bDelta: number } {
  const effectiveA = teamARating > 0 ? teamARating : 2.5;
  const effectiveB = teamBRating > 0 ? teamBRating : 2.5;
  const diff = (effectiveB - effectiveA) * 100;
  const expectedA = 1 / (1 + Math.pow(10, diff / 400));
  const actualA = teamAWon ? 1 : 0;
  const rawDelta = 0.3 * (actualA - expectedA);
  const aDelta = Number(rawDelta.toFixed(2));
  const bDelta = Number((-rawDelta).toFixed(2));
  return { aDelta, bDelta };
}

export function calculateNextReliability(
  current: number,
  action: "completed" | "lateCancel" | "noShow",
): number {
  if (action === "completed") return Math.min(100, Math.round(current + 2));
  if (action === "lateCancel") return Math.max(0, Math.round(current - 15));
  if (action === "noShow") return Math.max(0, Math.round(current - 25));
  return current;
}

/** Who won, from the point of view of team A: 1 win, 0.5 draw, 0 loss. */
export function matchOutcome(teamAScore: number, teamBScore: number): number {
  return teamAScore === teamBScore ? 0.5 : teamAScore > teamBScore ? 1 : 0;
}

export type TeamRatings = {id: string; rating: number};

/**
 * New rating for every player after a confirmed result. Each team plays as the
 * average of its players, and newcomers start at 2.5 on the 1 to 7 scale.
 */
export function rateTeams(
  teamA: TeamRatings[], teamB: TeamRatings[], teamAScore: number, teamBScore: number,
): Record<string, {rating: number; delta: number}> {
  if (!teamA.length || !teamB.length) throw new Error("Both teams need players.");
  const start = (value: number) => value > 0 ? value : 2.5;
  const average = (team: TeamRatings[]) => team.reduce((sum, player) => sum + start(player.rating), 0) / team.length;
  const expectedA = 1 / (1 + Math.pow(10, (average(teamB) - average(teamA)) * 100 / 400));
  const delta = 0.3 * (matchOutcome(teamAScore, teamBScore) - expectedA);
  const result: Record<string, {rating: number; delta: number}> = {};
  for (const [team, change] of [[teamA, delta], [teamB, -delta]] as const) {
    for (const player of team) {
      const before = start(player.rating);
      const rating = Number(Math.max(1, Math.min(7, before + change)).toFixed(2));
      result[player.id] = {rating, delta: Number((rating - before).toFixed(2))};
    }
  }
  return result;
}

/** True when the two lists split exactly the given players, with nobody missing or repeated. */
export function isFairSplit(players: string[], teamA: string[], teamB: string[]): boolean {
  const all = [...teamA, ...teamB];
  return teamA.length > 0 && teamB.length > 0 && Math.abs(teamA.length - teamB.length) <= 1
    && all.length === players.length && new Set(all).size === all.length
    && all.every(id => players.includes(id));
}

/** Women-only games are limited to players who chose "female" in their own profile. */
export function audienceAllows(audience: unknown, gender: unknown): boolean {
  return audience !== "women" || gender === "female";
}

/** Whether this game or booking took place at the court: it was not called off and has started. */
export function playedAt(
  record: {courtId?: unknown; status?: unknown; startUtc?: {toDate?: () => Date} | null},
  courtId: string,
  now: Date,
): boolean {
  const start = record.startUtc?.toDate?.();
  return record.courtId === courtId
    && ["confirmed", "checkedIn", "completed", "started"].includes(String(record.status))
    && start instanceof Date && start < now;
}
