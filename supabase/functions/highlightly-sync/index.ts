import { createClient } from "npm:@supabase/supabase-js@2";

const HIGHLIGHTLY_BASE_URL = "https://soccer.highlightly.net";
const EUROPEAN_COUNTRY_CODES = new Set([
  "AL", "AD", "AM", "AT", "AZ", "BY", "BE", "BA", "BG", "HR", "CY",
  "CZ", "DK", "EE", "FO", "FI", "FR", "GE", "DE", "GI", "GR", "HU",
  "IS", "IL", "IT", "KZ", "XK", "LV", "LI", "LT", "LU", "MT", "MD",
  "MC", "ME", "NL", "MK", "NO", "PL", "PT", "IE", "RO", "SM", "RS",
  "RU", "SK", "SI", "ES", "SE", "CH", "TR", "UA", "VA", "GB", "GB-ENG",
  "GB-NIR", "GB-SCO", "GB-WAL",
]);
const UEFA_INTERNATIONAL_LEAGUES = new Set([
  2486, // Ligue des champions de l'UEFA
  3337, // Ligue Europa de l'UEFA
  5039, // Ligue des nations de l'UEFA
  12698, // Ligue de la jeunesse de l'UEFA
  33122, // Championnat U21 de l'UEFA
  420327, // Championnat U19 de l'UEFA
  452665, // Supercoupe de l'UEFA
  722432, // Ligue Europa Conférence de l'UEFA
  724134, // Qualifications du Championnat U21 de l'UEFA
  754770, // Qualifications du Championnat U17 de l'UEFA
  760727, // Qualifications du Championnat U19 de l'UEFA
  784555, // Championnat U17 de l'UEFA
]);
const MAX_MATCH_IDS_PER_CALL = 20;
const MAX_UPCOMING_DAYS = 7;
const MAX_PLAYER_STATS_BACKFILL_MATCHES = 5;
const MATCH_PAGE_SIZE = 100;
const MAX_MATCH_PAGES_PER_DATE = 20;

type JsonObject = Record<string, unknown>;

class SyncRequestError extends Error {}

const supabaseSecretKeys = parseSecretKeys(Deno.env.get("SUPABASE_SECRET_KEYS"));
const supabaseUrl = Deno.env.get("SUPABASE_URL");
const configuredSecretKey = supabaseSecretKeys.default;
const supabaseSecretKey = typeof configuredSecretKey === "string"
  ? configuredSecretKey
  : Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const highlightlyKey = Deno.env.get("HIGHLIGHTLY_API_KEY");

if (!supabaseUrl || !supabaseSecretKey || !highlightlyKey) {
  throw new Error("Missing required server environment configuration.");
}

const supabase = createClient(supabaseUrl, supabaseSecretKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "apikey, authorization, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }
  if (!isAuthorizedRequest(request)) {
    return jsonResponse({ error: "Supabase secret-key authorization required." }, 401);
  }

  try {
    const body = await request.json() as JsonObject;
    if (body.mode === "date") {
      return jsonResponse(await syncDate(body.date));
    }
    if (body.mode === "live") {
      const result = await syncDate(parisDateToday());
      return jsonResponse({
        mode: "live",
        date: result.date,
        scanned: result.scanned,
        europeanMatches: result.europeanMatches,
      });
    }
    if (body.mode === "upcoming") {
      return jsonResponse(await syncUpcoming(body.startDate, body.days));
    }
    if (body.mode === "match_ids") {
      return jsonResponse(await syncMatchIds(body.matchIds, body.includeBoxScore));
    }
    if (body.mode === "player_stats_backfill") {
      return jsonResponse(await syncMissingPlayerStats(body.limit));
    }
    if (body.mode === "standings") {
      return jsonResponse(await syncStandings(body.leagueIds));
    }
    return jsonResponse({ error: "mode must be 'date', 'live', 'upcoming', 'match_ids', 'player_stats_backfill' or 'standings'." }, 400);
  } catch (error) {
    console.error("Highlightly sync failed:", error);
    return jsonResponse(
      { error: safeErrorMessage(error) },
      error instanceof SyncRequestError ? 400 : 502,
    );
  }
});

function parseSecretKeys(value: string | undefined): JsonObject {
  if (!value) return {};
  try {
    return asObject(JSON.parse(value));
  } catch {
    throw new Error("Supabase secret-key configuration is invalid.");
  }
}

function isAuthorizedRequest(request: Request): boolean {
  const apiKey = request.headers.get("apikey");
  if (apiKey !== null) return apiKey === supabaseSecretKey;
  return hasServiceRoleJwt(request.headers.get("authorization"));
}

function hasServiceRoleJwt(authorization: string | null): boolean {
  if (!authorization?.startsWith("Bearer ")) return false;
  const token = authorization.slice("Bearer ".length);
  const payload = token.split(".")[1];
  if (!payload) return false;
  try {
    let normalized = payload.replaceAll("-", "+").replaceAll("_", "/");
    normalized += "=".repeat((4 - normalized.length % 4) % 4);
    const claims = JSON.parse(atob(normalized)) as JsonObject;
    return claims.role === "service_role";
  } catch {
    return false;
  }
}

async function syncDate(value: unknown) {
  const date = validateDate(value);
  const allMatches = await matchesOnDate(date);
  const europeanMatches = allMatches.filter(isEuropeanMatch);
  for (const match of europeanMatches) await upsertMatchSummary(match);
  return {
    mode: "date",
    date,
    scanned: allMatches.length,
    europeanMatches: europeanMatches.length,
  };
}

async function syncUpcoming(startDateValue: unknown, daysValue: unknown) {
  const startDate = startDateValue === undefined
    ? parisDateToday()
    : validateDate(startDateValue);
  const days = daysValue === undefined ? MAX_UPCOMING_DAYS : numberOrNull(daysValue);
  if (days === null || days < 1 || days > MAX_UPCOMING_DAYS) {
    throw new SyncRequestError(`days must be between 1 and ${MAX_UPCOMING_DAYS}.`);
  }

  const dates = [];
  for (let offset = 0; offset < days; offset++) {
    const date = addDays(startDate, offset);
    const allMatches = await matchesOnDate(date);
    const europeanMatches = allMatches.filter(isEuropeanMatch);
    for (const match of europeanMatches) await upsertMatchSummary(match);
    dates.push({ date, scanned: allMatches.length, europeanMatches: europeanMatches.length });
  }
  return { mode: "upcoming", startDate, days, dates };
}

async function syncStandings(leagueIdsValue: unknown) {
  const targets = leagueIdsValue === undefined
    ? await activeCompetitionsForStandings()
    : await selectedCompetitionsForStandings(validateLeagueIds(leagueIdsValue));
  const results = [];

  for (const target of targets) {
    const url = new URL(`${HIGHLIGHTLY_BASE_URL}/standings`);
    url.searchParams.set("leagueId", String(target.leagueId));
    url.searchParams.set("season", String(target.season));
    const payload = asObject(await highlightlyGet(url));
    const league = asObject(payload.league);
    const competition = await upsertCompetition({
      external_id: String(target.leagueId),
      name: stringOr(league.name, target.name),
      country: target.country,
      season: String(target.season),
      logo_url: nullableString(league.logo),
      updated_at: new Date().toISOString(),
    });
    let rows = 0;
    for (const groupValue of array(payload.groups)) {
      const group = asObject(groupValue);
      for (const standingValue of array(group.standings)) {
        const standing = asObject(standingValue);
        const team = asObject(standing.team);
        const externalTeamId = numberOrNull(team.id);
        const position = numberOrNull(standing.position);
        if (externalTeamId === null || position === null || position < 1) continue;
        const localTeam = await upsertTeam(team);
        const total = asObject(standing.total);
        const home = asObject(standing.home);
        const away = asObject(standing.away);
        const { error } = await supabase.from("league_standings").upsert({
          competition_id: competition.id,
          team_id: localTeam.id,
          season: target.season,
          group_name: stringOr(group.name, ""),
          position,
          points: numberOrNull(standing.points) ?? 0,
          games: numberOrNull(total.games) ?? 0,
          wins: numberOrNull(total.wins) ?? 0,
          draws: numberOrNull(total.draws) ?? 0,
          losses: numberOrNull(total.loses) ?? 0,
          goals_for: numberOrNull(total.scoredGoals) ?? 0,
          goals_against: numberOrNull(total.receivedGoals) ?? 0,
          home_stats: home,
          away_stats: away,
          updated_at: new Date().toISOString(),
        }, { onConflict: "competition_id,team_id,season,group_name" });
        if (error) throw error;
        rows++;
      }
    }
    results.push({ leagueId: target.leagueId, season: target.season, rows });
  }
  return { mode: "standings", competitions: results };
}

async function selectedCompetitionsForStandings(leagueIds: number[]) {
  const { data, error } = await supabase
    .from("competitions")
    .select("external_id,name,country,season")
    .in("external_id", leagueIds.map(String));
  if (error) throw error;
  const targets = array(data).map((value) => {
    const competition = asObject(value);
    const leagueId = numberOrNull(competition.external_id);
    const season = numberOrNull(competition.season);
    if (leagueId === null || season === null) return null;
    return {
      leagueId,
      season,
      name: stringOr(competition.name, `Competition ${leagueId}`),
      country: stringOr(competition.country, "Europe"),
    };
  }).filter((value) => value !== null);
  return targets;
}

async function activeCompetitionsForStandings() {
  const today = parisDateToday();
  const { data, error } = await supabase
    .from("matches")
    .select("competition:competitions!inner(external_id,name,country,season)")
    .gte("kickoff_at", `${addDays(today, -60)}T00:00:00Z`)
    .lte("kickoff_at", `${addDays(today, 30)}T23:59:59Z`)
    .neq("status", "cancelled")
    .limit(5000);
  if (error) throw error;
  const unique = new Map<string, JsonObject>();
  for (const rowValue of array(data)) {
    const row = asObject(rowValue);
    const competition = asObject(row.competition);
    const leagueId = numberOrNull(competition.external_id);
    const season = numberOrNull(competition.season);
    if (leagueId === null || season === null) continue;
    unique.set(`${leagueId}:${season}`, {
      leagueId,
      season,
      name: stringOr(competition.name, `Competition ${leagueId}`),
      country: stringOr(competition.country, "Europe"),
    });
  }
  return [...unique.values()];
}

function validateLeagueIds(value: unknown) {
  if (!Array.isArray(value) || value.length < 1 || value.length > 40) {
    throw new SyncRequestError("leagueIds must contain between 1 and 40 IDs.");
  }
  const ids = value.map(numberOrNull);
  if (ids.some((id) => id === null || id <= 0) || new Set(ids).size !== ids.length) {
    throw new SyncRequestError("leagueIds must be unique positive numbers.");
  }
  return ids as number[];
}

async function matchesOnDate(date: string): Promise<JsonObject[]> {
  const results: JsonObject[] = [];
  let totalCount = Number.POSITIVE_INFINITY;
  let offset = 0;
  let pageCount = 0;

  while (offset < totalCount) {
    pageCount++;
    if (pageCount > MAX_MATCH_PAGES_PER_DATE) {
      throw new Error(`Highlightly returned too many matches for ${date}; page limit reached.`);
    }
    const url = new URL(`${HIGHLIGHTLY_BASE_URL}/matches`);
    url.searchParams.set("date", date);
    url.searchParams.set("timezone", "Europe/Paris");
    url.searchParams.set("limit", String(MATCH_PAGE_SIZE));
    url.searchParams.set("offset", String(offset));
    const envelope = asObject(await highlightlyGet(url));
    const page = array(envelope.data).map(asObject);
    results.push(...page);

    const pagination = asObject(envelope.pagination);
    const nextTotal = numberOrNull(pagination.totalCount);
    if (nextTotal === null) break;
    totalCount = nextTotal;
    if (page.length === 0) break;
    offset += numberOrNull(pagination.limit) ?? MATCH_PAGE_SIZE;
  }
  return results;
}

async function syncMatchIds(value: unknown, includeBoxScoreValue: unknown) {
  if (!Array.isArray(value) || value.length < 1 || value.length > MAX_MATCH_IDS_PER_CALL) {
    throw new SyncRequestError(`matchIds must contain between 1 and ${MAX_MATCH_IDS_PER_CALL} IDs.`);
  }
  const matchIds = [...new Set(value.map((item) => String(item)))];
  if (matchIds.length !== value.length || matchIds.some((id) => !/^\d{1,15}$/.test(id))) {
    throw new SyncRequestError("matchIds must be unique numeric Highlightly IDs.");
  }
  const includeBoxScore = includeBoxScoreValue === true;
  const result = [];

  for (const matchId of matchIds) {
    const detailPayload = await highlightlyGet(`${HIGHLIGHTLY_BASE_URL}/matches/${matchId}`);
    const detail = unwrapObject(detailPayload);
    const leagueId = numberOrNull(asObject(detail.league).id);
    if (!isEuropeanMatch(detail)) {
      throw new SyncRequestError(`Match ${matchId} is outside the configured European competitions.`);
    }

    const dbMatch = await upsertMatchSummary(detail);
    await upsertTeamStatistics(dbMatch.id, detail.statistics, detail);
    await upsertEvents(dbMatch.id, detail.events);

    let playerCount = 0;
    if (includeBoxScore) {
      const boxScore = await highlightlyGet(`${HIGHLIGHTLY_BASE_URL}/box-score/${matchId}`);
      playerCount = await upsertBoxScore(dbMatch.id, boxScore);
    }
    result.push({ matchId, leagueId, events: array(detail.events).length, players: playerCount });
  }
  return { mode: "match_ids", includeBoxScore, matches: result };
}

async function syncMissingPlayerStats(limitValue: unknown) {
  const limit = limitValue === undefined ? MAX_PLAYER_STATS_BACKFILL_MATCHES : numberOrNull(limitValue);
  if (limit === null || limit < 1 || limit > MAX_PLAYER_STATS_BACKFILL_MATCHES) {
    throw new SyncRequestError(`limit must be between 1 and ${MAX_PLAYER_STATS_BACKFILL_MATCHES}.`);
  }
  const now = new Date();
  const seasonStartYear = now.getUTCMonth() >= 6
    ? now.getUTCFullYear()
    : now.getUTCFullYear() - 1;
  const matchIds: string[] = [];
  const pageSize = 100;
  let offset = 0;
  while (matchIds.length < limit && offset < 20000) {
    const { data, error } = await supabase
      .from("matches")
      .select("external_id,player_stats:player_match_stats(id,team_id)")
      .eq("status", "finished")
      .gte("kickoff_at", `${seasonStartYear}-07-01T00:00:00.000Z`)
      .lt("kickoff_at", now.toISOString())
      .order("kickoff_at", { ascending: true })
      .range(offset, offset + pageSize - 1);
    if (error) throw error;
    const page = array(data);
    for (const value of page) {
      const row = asObject(value);
      const stats = array(row.player_stats);
      if (stats.length > 0 && !stats.some((stat) => asObject(stat).team_id == null)) continue;
      const externalId = nullableString(row.external_id);
      if (externalId && /^\d{1,15}$/.test(externalId)) matchIds.push(externalId);
      if (matchIds.length >= limit) break;
    }
    if (page.length < pageSize) break;
    offset += pageSize;
  }
  if (matchIds.length === 0) {
    return { mode: "player_stats_backfill", matches: [], apiRequests: 0 };
  }
  const result = await syncMatchIds(matchIds, true);
  return { ...result, mode: "player_stats_backfill", apiRequests: matchIds.length * 2 };
}

async function upsertMatchSummary(match: JsonObject) {
  const league = asObject(match.league);
  const home = asObject(match.homeTeam);
  const away = asObject(match.awayTeam);
  const state = asObject(match.state);
  const leagueId = numberOrNull(league.id);
  const homeId = numberOrNull(home.id);
  const awayId = numberOrNull(away.id);
  const kickoffAt = typeof match.date === "string" ? new Date(match.date) : null;

  if (leagueId === null || homeId === null || awayId === null || !kickoffAt || Number.isNaN(kickoffAt.getTime())) {
    throw new Error("Highlightly match is missing a league, team ID, or valid kickoff date.");
  }
  if (!isEuropeanMatch(match)) {
    throw new SyncRequestError(`League ${leagueId} is outside the configured European competitions.`);
  }

  const competition = await upsertCompetition({
    external_id: String(leagueId),
    name: stringOr(league.name, `Competition ${leagueId}`),
    country: stringOr(asObject(match.country).name, "Europe"),
    season: league.season == null ? null : String(league.season),
    logo_url: nullableString(league.logo),
    updated_at: new Date().toISOString(),
  });
  const homeTeam = await upsertTeam(home);
  const awayTeam = await upsertTeam(away);
  const score = parseScore(asObject(state.score).current);
  const status = matchStatus(state.description);

  const { data, error } = await supabase
    .from("matches")
    .upsert({
      external_id: String(match.id),
      competition_id: competition.id,
      home_team_id: homeTeam.id,
      away_team_id: awayTeam.id,
      kickoff_at: kickoffAt.toISOString(),
      status,
      home_score: score?.home ?? null,
      away_score: score?.away ?? null,
      updated_at: new Date().toISOString(),
    }, { onConflict: "external_id" })
    .select("id")
    .single();
  if (error) throw error;
  return data;
}

async function upsertCompetition(row: JsonObject) {
  const { data, error } = await supabase
    .from("competitions")
    .upsert(row, { onConflict: "external_id" })
    .select("id")
    .single();
  if (error) throw error;
  return data;
}

async function upsertTeam(team: JsonObject) {
  const externalId = numberOrNull(team.id);
  if (externalId === null) throw new Error("Highlightly team has no numeric ID.");
  const venue = asObject(team.venue) ?? asObject(team.stadium);
  const coach = asObject(team.coach) ?? asObject(team.manager);
  const row: JsonObject = {
    external_id: String(externalId),
    name: stringOr(team.name, `Team ${externalId}`),
    logo_url: nullableString(team.logo),
    updated_at: new Date().toISOString(),
  };
  const stadium = nullableString(team.stadium) ??
    nullableString(venue?.name);
  const city = nullableString(team.city) ??
    nullableString(venue?.city) ??
    nullableString(asObject(venue?.location)?.city);
  const coachName = nullableString(team.coach) ??
    nullableString(team.manager) ??
    nullableString(coach?.name) ??
    nullableString(coach?.fullName);
  const president = nullableString(team.president) ??
    nullableString(team.chairman) ??
    nullableString(asObject(team.president)?.name);
  if (stadium) row.stadium = stadium;
  if (city) row.city = city;
  if (coachName) row.coach = coachName;
  if (president) row.president = president;
  const { data, error } = await supabase
    .from("teams")
    .upsert(row, { onConflict: "external_id" })
    .select("id")
    .single();
  if (error) throw error;
  return data;
}

async function upsertPlayer(player: JsonObject) {
  const externalId = numberOrNull(player.id);
  if (externalId === null || externalId <= 0) return null;
  const fullName = stringOr(player.fullName, stringOr(player.name, `Player ${externalId}`));
  const { data, error } = await supabase
    .from("players")
    .upsert({
      external_id: String(externalId),
      full_name: fullName,
      position: nullableString(player.position),
      photo_url: nullableString(player.logo),
      updated_at: new Date().toISOString(),
    }, { onConflict: "external_id" })
    .select("id")
    .single();
  if (error) throw error;
  return data.id as string;
}

async function upsertTeamStatistics(
  matchId: string,
  value: unknown,
  match: JsonObject,
) {
  const state = asObject(match.state);
  const score = parseScore(asObject(state.score).current);
  const scoreAvailable = score !== null &&
    ["live", "finished"].includes(matchStatus(state.description));
  const homeExternalId = numberOrNull(asObject(match.homeTeam).id);
  const awayExternalId = numberOrNull(asObject(match.awayTeam).id);
  const rows = [];
  for (const entryValue of array(value)) {
    const entry = asObject(entryValue);
    const team = asObject(entry.team);
    const externalTeamId = numberOrNull(team.id);
    if (externalTeamId === null) continue;
    const localTeam = await upsertTeam(team);
    const rawStats: JsonObject = {};
    for (const statisticValue of array(entry.statistics)) {
      const statistic = asObject(statisticValue);
      const label = stringOr(statistic.displayName, "");
      if (label) rawStats[label] = statistic.value ?? null;
    }
    const rawPossession = statNumber(rawStats, ["possession", "possession %"]);
    const shotsOnTarget = statNumber(rawStats, ["shots on target"]);
    const shotsOffTarget = statNumber(rawStats, ["shots off target"]);
    const blockedShots = statNumber(rawStats, ["blocked shots"]);
    const totalShots = statNumber(rawStats, ["total shots", "shots"]) ??
      (shotsOnTarget !== null && shotsOffTarget !== null && blockedShots !== null
        ? shotsOnTarget + shotsOffTarget + blockedShots
        : null);
    const isHomeTeam = externalTeamId === homeExternalId;
    const isAwayTeam = externalTeamId === awayExternalId;
    const scoreFor = scoreAvailable
      ? isHomeTeam ? score!.home : isAwayTeam ? score!.away : null
      : null;
    const scoreAgainst = scoreAvailable
      ? isHomeTeam ? score!.away : isAwayTeam ? score!.home : null
      : null;
    rows.push({
      match_id: matchId,
      team_id: localTeam.id,
      possession: rawPossession !== null && rawPossession > 0 && rawPossession <= 1
        ? rawPossession * 100
        : rawPossession,
      shots: totalShots,
      shots_on_target: shotsOnTarget,
      goals: statNumber(rawStats, ["goals", "goals scored"]) ?? scoreFor,
      goals_conceded: statNumber(rawStats, ["goals conceded", "goals against"]) ?? scoreAgainst,
      xg: statNumber(rawStats, ["expected goals", "xg"]),
      raw_stats: rawStats,
      updated_at: new Date().toISOString(),
    });
  }
  if (rows.length === 0) return;
  const { error } = await supabase
    .from("team_match_stats")
    .upsert(rows, { onConflict: "match_id,team_id" });
  if (error) throw error;
}

async function upsertEvents(matchId: string, value: unknown) {
  const rows = [];
  for (const itemValue of array(value)) {
    const item = asObject(itemValue);
    const team = asObject(item.team);
    const teamId = numberOrNull(team.id);
    const playerId = numberOrNull(item.playerId);
    const assistingPlayerId = numberOrNull(item.assistingPlayerId);
    const localTeam = teamId === null ? null : await upsertTeam(team);
    const localPlayer = playerId === null || playerId <= 0
      ? null
      : await upsertPlayer({ id: playerId, name: item.player });
    const localAssist = assistingPlayerId === null || assistingPlayerId <= 0
      ? null
      : await upsertPlayer({ id: assistingPlayerId, name: item.assist });
    const fingerprint = await sha256(JSON.stringify(item));
    rows.push({
      match_id: matchId,
      external_fingerprint: fingerprint,
      team_id: localTeam?.id ?? null,
      player_id: localPlayer,
      assisting_player_id: localAssist,
      event_time: stringOr(item.time, "?"),
      event_type: stringOr(item.type, "Unknown"),
      player_name: nullableString(item.player),
      assisting_player_name: nullableString(item.assist),
      substituted_player_name: nullableString(item.substituted),
      raw_payload: item,
      updated_at: new Date().toISOString(),
    });
  }
  if (rows.length === 0) return;
  const { error } = await supabase
    .from("match_events")
    .upsert(rows, { onConflict: "match_id,external_fingerprint" });
  if (error) throw error;
}

async function upsertBoxScore(matchId: string, value: unknown) {
  const teams = Array.isArray(value) ? value : [];
  const rows = [];
  for (const teamValue of teams) {
    const teamBox = asObject(teamValue);
    const team = asObject(teamBox.team);
    const externalTeamId = numberOrNull(team.id);
    const localTeamId = externalTeamId === null ? null : (await upsertTeam(team)).id as string;
    for (const playerValue of array(teamBox.players)) {
      const player = asObject(playerValue);
      const playerId = await upsertPlayer(player);
      if (!playerId) continue;
      const stats = asObject(player.statistics);
      rows.push({
        match_id: matchId,
        player_id: playerId,
        team_id: localTeamId,
        minutes_played: numberOrNull(player.minutesPlayed),
        goals: numberOrNull(stats.goalsScored) ?? 0,
        assists: numberOrNull(stats.assists) ?? 0,
        rating: numericString(player.matchRating),
        raw_stats: { ...stats, position: player.position ?? null, shirtNumber: player.shirtNumber ?? null },
        updated_at: new Date().toISOString(),
      });
    }
  }
  if (rows.length === 0) return 0;
  const { error } = await supabase
    .from("player_match_stats")
    .upsert(rows, { onConflict: "match_id,player_id" });
  if (error) throw error;
  return rows.length;
}

async function highlightlyGet(input: string | URL): Promise<unknown> {
  const response = await fetch(input, {
    headers: { "x-rapidapi-key": highlightlyKey! },
    signal: AbortSignal.timeout(15000),
  });
  if (!response.ok) {
    throw new Error(`Highlightly request failed with HTTP ${response.status}.`);
  }
  return await response.json();
}

async function sha256(value: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function parseScore(value: unknown): { home: number; away: number } | null {
  if (typeof value !== "string") return null;
  const match = value.match(/^\s*(\d+)\s*[-:]\s*(\d+)\s*$/);
  return match ? { home: Number(match[1]), away: Number(match[2]) } : null;
}

function isEuropeanMatch(match: JsonObject) {
  const league = asObject(match.league);
  const country = asObject(match.country);
  const leagueId = numberOrNull(league.id);
  const countryCode = nullableString(country.code)?.toUpperCase();
  const leagueName = stringOr(league.name, "");
  if (/(women|feminin|femenino|femminile|frauen)/i.test(leagueName)) return false;
  return (leagueId !== null && UEFA_INTERNATIONAL_LEAGUES.has(leagueId)) ||
    (countryCode !== undefined && EUROPEAN_COUNTRY_CODES.has(countryCode));
}

function validateDate(value: unknown): string {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    throw new SyncRequestError("date must use YYYY-MM-DD format.");
  }
  const parsedDate = new Date(`${value}T00:00:00Z`);
  if (Number.isNaN(parsedDate.getTime()) || parsedDate.toISOString().slice(0, 10) !== value) {
    throw new SyncRequestError("date is invalid.");
  }
  return value;
}

function addDays(date: string, days: number) {
  const parsed = new Date(`${date}T00:00:00Z`);
  parsed.setUTCDate(parsed.getUTCDate() + days);
  return parsed.toISOString().slice(0, 10);
}

function parisDateToday() {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: "Europe/Paris",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(new Date());
  const value = Object.fromEntries(parts.map((part) => [part.type, part.value]));
  return `${value.year}-${value.month}-${value.day}`;
}

function matchStatus(value: unknown) {
  const state = typeof value === "string" ? value.toLowerCase() : "";
  if (["first half", "second half", "half time", "extra time", "break time", "penalties", "in progress", "interrupted", "suspended"].includes(state)) return "live";
  if (["finished", "finished after penalties", "finished after extra time", "awarded"].includes(state)) return "finished";
  if (state === "postponed") return "postponed";
  if (state === "cancelled") return "cancelled";
  return "scheduled";
}

function statNumber(stats: JsonObject, aliases: string[]) {
  const wanted = new Set(aliases.map(normalizeLabel));
  for (const [label, value] of Object.entries(stats)) {
    if (wanted.has(normalizeLabel(label))) return numberOrNull(value);
  }
  return null;
}

function normalizeLabel(value: string) {
  return value.toLowerCase().replace(/[^a-z0-9]/g, "");
}

function numericString(value: unknown) {
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (typeof value !== "string") return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : null;
}

function numberOrNull(value: unknown): number | null {
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (typeof value === "string" && value.trim() !== "") {
    const parsed = Number(value);
    return Number.isFinite(parsed) ? parsed : null;
  }
  return null;
}

function stringOr(value: unknown, fallback: string) {
  return typeof value === "string" && value.trim() !== "" ? value.trim() : fallback;
}

function nullableString(value: unknown) {
  return typeof value === "string" && value.trim() !== "" ? value.trim() : null;
}

function asObject(value: unknown): JsonObject {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as JsonObject
    : {};
}

function array(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function unwrapObject(value: unknown): JsonObject {
  if (Array.isArray(value)) return asObject(value[0]);
  return asObject(value);
}

function safeErrorMessage(error: unknown) {
  if (error instanceof Error) return error.message;
  return "Unexpected synchronization error.";
}

function jsonResponse(body: JsonObject, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
