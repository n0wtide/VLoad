import type { DatabaseSync } from "node:sqlite";
import type {
  GradeBand,
  GymCreateInput,
  GymUpdateInput,
  SyncSessionPayload,
} from "../domain/schemas.js";
import type {
  AttemptBucket,
  AttemptResult,
  ClimbStyle,
  ClimbTechnique,
  ProblemStatus,
  WallAngle,
} from "../domain/vocabulary.js";

export class AppError extends Error {
  readonly statusCode: number;

  constructor(statusCode: number, message: string) {
    super(message);
    this.statusCode = statusCode;
  }
}

export class BadRequestError extends AppError {
  constructor(message: string) {
    super(400, message);
  }
}

export class NotFoundError extends AppError {
  constructor(message: string) {
    super(404, message);
  }
}

export class ConflictError extends AppError {
  constructor(message: string) {
    super(409, message);
  }
}

export interface GymRecord {
  id: string;
  name: string;
  brand: string | null;
  branchName: string | null;
  latitude: number | null;
  longitude: number | null;
  geofenceRadiusM: number;
  gradeBands: GradeBand[];
  hardnessOffset: number;
  notes: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface SessionSummary {
  id: string;
  gymId: string;
  gymName: string;
  gymBrand: string | null;
  gymBranchName: string | null;
  startedAt: string;
  endedAt: string | null;
  durationSec: number | null;
  warmupDurationSec: number | null;
  avgHr: number | null;
  maxHr: number | null;
  activeKcal: number | null;
  hrZones: Record<string, number> | null;
  srpe: number | null;
  notes: string | null;
  source: string;
  syncVersion: number;
  activeAttemptCount: number;
  totalAttemptCount: number;
  createdAt: string;
  updatedAt: string;
}

export interface SessionAttemptDetail {
  id: string;
  sessionId: string;
  problemId: string;
  attemptBucket: AttemptBucket;
  attemptCount: number | null;
  result: AttemptResult;
  isContinuation: boolean;
  recordedAt: string;
  undoneAt: string | null;
  problem: {
    id: string;
    gymId: string;
    gradeCode: string;
    gradeLabel: string;
    nominalV: number | null;
    effectiveV: number | null;
    wallAngle: WallAngle;
    styles: ClimbStyle[];
    techniques: ClimbTechnique[];
    status: ProblemStatus;
    firstSeenAt: string;
  };
}

export interface SessionDetail extends SessionSummary {
  attempts: SessionAttemptDetail[];
}

export interface BoulderProblemRecord {
  id: string;
  gymId: string;
  gradeCode: string;
  gradeLabel: string;
  nominalV: number | null;
  effectiveV: number | null;
  wallAngle: WallAngle;
  styles: ClimbStyle[];
  techniques: ClimbTechnique[];
  status: ProblemStatus;
  firstSeenAt: string;
  lastAttemptAt: string | null;
  priorAttempts: number;
  createdAt: string;
  updatedAt: string;
}

export interface SyncSessionResult {
  ok: true;
  sessionId: string;
  stats: {
    session: "created" | "updated";
    problemsCreated: number;
    problemsUpdated: number;
    attemptsCreated: number;
    attemptsUpdated: number;
  };
}

interface GymRow {
  id: string;
  name: string;
  brand: string | null;
  branch_name: string | null;
  latitude: number | null;
  longitude: number | null;
  geofence_radius_m: number;
  grade_bands_json: string;
  hardness_offset: number;
  notes: string | null;
  created_at: string;
  updated_at: string;
}

function mapGymRow(row: GymRow): GymRecord {
  return {
    id: row.id,
    name: row.name,
    brand: row.brand,
    branchName: row.branch_name,
    latitude: row.latitude,
    longitude: row.longitude,
    geofenceRadiusM: row.geofence_radius_m,
    gradeBands: JSON.parse(row.grade_bands_json) as GradeBand[],
    hardnessOffset: row.hardness_offset,
    notes: row.notes,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

interface BoulderProblemRow {
  id: string;
  gym_id: string;
  grade_code: string;
  grade_label: string;
  nominal_v: number | null;
  effective_v: number | null;
  wall_angle: WallAngle;
  styles_json: string;
  techniques_json: string;
  status: ProblemStatus;
  first_seen_at: string;
  last_attempt_at: string | null;
  prior_attempts: number;
  created_at: string;
  updated_at: string;
}

function mapBoulderProblemRow(row: BoulderProblemRow): BoulderProblemRecord {
  return {
    id: row.id,
    gymId: row.gym_id,
    gradeCode: row.grade_code,
    gradeLabel: row.grade_label,
    nominalV: row.nominal_v,
    effectiveV: row.effective_v,
    wallAngle: row.wall_angle,
    styles: JSON.parse(row.styles_json) as ClimbStyle[],
    techniques: JSON.parse(row.techniques_json) as ClimbTechnique[],
    status: row.status,
    firstSeenAt: row.first_seen_at,
    lastAttemptAt: row.last_attempt_at,
    priorAttempts: Number(row.prior_attempts ?? 0),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function listProblems(
  db: DatabaseSync,
  filters?: { gymId?: string; status?: ProblemStatus }
): BoulderProblemRecord[] {
  const conditions: string[] = [];
  const params: string[] = [];

  if (filters?.gymId) {
    conditions.push("gym_id = ?");
    params.push(filters.gymId);
  }
  if (filters?.status) {
    conditions.push("status = ?");
    params.push(filters.status);
  }

  const whereClause =
    conditions.length > 0 ? `WHERE ${conditions.join(" AND ")}` : "";
  const rows = db
    .prepare(
      `SELECT p.*,
        (SELECT a.recorded_at FROM climb_attempts a
          WHERE a.problem_id = p.id AND a.undone_at IS NULL
          ORDER BY julianday(a.recorded_at) DESC LIMIT 1) AS last_attempt_at,
        COALESCE((SELECT SUM(COALESCE(a.attempt_count,
          CASE a.attempt_bucket
            WHEN 'flash' THEN 1
            WHEN '2' THEN 2
            WHEN '3' THEN 3
            WHEN '4' THEN 4
            WHEN '5' THEN 5
            WHEN '6' THEN 6
            WHEN '7' THEN 7
            WHEN 'gt7' THEN 8
            ELSE 0
          END))
          FROM climb_attempts a
          WHERE a.problem_id = p.id AND a.undone_at IS NULL), 0) AS prior_attempts
        FROM boulder_problems p ${whereClause}
        ORDER BY julianday(COALESCE(last_attempt_at, first_seen_at)) DESC, p.id`
    )
    .all(...params) as unknown as BoulderProblemRow[];

  return rows.map(mapBoulderProblemRow);
}

export function listGyms(db: DatabaseSync): GymRecord[] {
  const rows = db
    .prepare("SELECT * FROM gyms ORDER BY created_at ASC, name ASC")
    .all() as unknown as GymRow[];
  return rows.map(mapGymRow);
}

export function getGymById(db: DatabaseSync, id: string): GymRecord | null {
  const row = db
    .prepare("SELECT * FROM gyms WHERE id = ?")
    .get(id) as unknown as GymRow | undefined;
  return row ? mapGymRow(row) : null;
}

export function createGym(db: DatabaseSync, input: GymCreateInput): GymRecord {
  const existing = getGymById(db, input.id);
  if (existing) {
    throw new ConflictError(`Gym already exists: ${input.id}`);
  }

  const now = new Date().toISOString();
  db.prepare(`
    INSERT INTO gyms (
      id,
      name,
      brand,
      branch_name,
      latitude,
      longitude,
      geofence_radius_m,
      grade_bands_json,
      hardness_offset,
      notes,
      created_at,
      updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `).run(
    input.id,
    input.name,
    input.brand ?? null,
    input.branchName ?? null,
    input.latitude ?? null,
    input.longitude ?? null,
    input.geofenceRadiusM,
    JSON.stringify(input.gradeBands),
    input.hardnessOffset,
    input.notes ?? null,
    now,
    now
  );

  return getGymById(db, input.id)!;
}

export function updateGym(
  db: DatabaseSync,
  id: string,
  input: GymUpdateInput
): GymRecord {
  const existing = getGymById(db, id);
  if (!existing) {
    throw new NotFoundError(`Gym not found: ${id}`);
  }

  const now = new Date().toISOString();
  db.prepare(`
    UPDATE gyms SET
      name = ?,
      brand = ?,
      branch_name = ?,
      latitude = ?,
      longitude = ?,
      geofence_radius_m = ?,
      grade_bands_json = ?,
      hardness_offset = ?,
      notes = ?,
      updated_at = ?
    WHERE id = ?
  `).run(
    input.name ?? existing.name,
    input.brand !== undefined ? input.brand : existing.brand,
    input.branchName !== undefined ? input.branchName : existing.branchName,
    input.latitude !== undefined ? input.latitude : existing.latitude,
    input.longitude !== undefined ? input.longitude : existing.longitude,
    input.geofenceRadiusM ?? existing.geofenceRadiusM,
    JSON.stringify(input.gradeBands ?? existing.gradeBands),
    input.hardnessOffset ?? existing.hardnessOffset,
    input.notes !== undefined ? input.notes : existing.notes,
    now,
    id
  );

  return getGymById(db, id)!;
}

function resolveNominalV(
  providedNominalV: number | null | undefined,
  gradeCode: string,
  gym: GymRecord
): number | null {
  if (providedNominalV !== undefined) {
    return providedNominalV;
  }
  const band = gym.gradeBands.find((item) => item.code === gradeCode);
  if (!band || band.nominalVMin === null || band.nominalVMax === null) {
    return null;
  }
  return (band.nominalVMin + band.nominalVMax) / 2;
}

export function syncSession(
  db: DatabaseSync,
  payload: SyncSessionPayload
): SyncSessionResult {
  const now = new Date().toISOString();
  const gymCache = new Map<string, GymRecord>();

  const requireGym = (gymId: string): GymRecord => {
    const cached = gymCache.get(gymId);
    if (cached) {
      return cached;
    }
    const found = getGymById(db, gymId);
    if (!found) {
      throw new BadRequestError(`Unknown gymId: ${gymId}`);
    }
    gymCache.set(gymId, found);
    return found;
  };

  db.exec("BEGIN IMMEDIATE;");
  try {
    requireGym(payload.session.gymId);

    const existingSession = db
      .prepare("SELECT id FROM sessions WHERE id = ?")
      .get(payload.session.id) as { id: string } | undefined;
    const sessionAction: "created" | "updated" = existingSession
      ? "updated"
      : "created";

    db.prepare(`
      INSERT INTO sessions (
        id,
        gym_id,
        started_at,
        ended_at,
        duration_sec,
        warmup_duration_sec,
        avg_hr,
        max_hr,
        active_kcal,
        hr_zones_json,
        srpe,
        notes,
        source,
        sync_version,
        created_at,
        updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        gym_id = excluded.gym_id,
        started_at = excluded.started_at,
        ended_at = excluded.ended_at,
        duration_sec = excluded.duration_sec,
        warmup_duration_sec = excluded.warmup_duration_sec,
        avg_hr = excluded.avg_hr,
        max_hr = excluded.max_hr,
        active_kcal = excluded.active_kcal,
        hr_zones_json = excluded.hr_zones_json,
        srpe = excluded.srpe,
        notes = excluded.notes,
        source = excluded.source,
        sync_version = excluded.sync_version,
        updated_at = excluded.updated_at
    `).run(
      payload.session.id,
      payload.session.gymId,
      payload.session.startedAt,
      payload.session.endedAt ?? null,
      payload.session.durationSec ?? null,
      payload.session.warmupDurationSec ?? null,
      payload.session.avgHr ?? null,
      payload.session.maxHr ?? null,
      payload.session.activeKcal ?? null,
      payload.session.hrZones ? JSON.stringify(payload.session.hrZones) : null,
      payload.session.srpe ?? null,
      payload.session.notes ?? null,
      payload.session.source,
      payload.session.syncVersion,
      now,
      now
    );

    let problemsCreated = 0;
    let problemsUpdated = 0;

    const checkProblemStmt = db.prepare(
      "SELECT id FROM boulder_problems WHERE id = ?"
    );
    // A late upload/retry still owns its attempts, never a newer session's shared route.
    const hasNewerSession = db.prepare(`
      SELECT 1 FROM climb_attempts a JOIN sessions s ON s.id = a.session_id
      WHERE a.problem_id = ? AND a.session_id <> ? AND a.undone_at IS NULL
        AND julianday(s.started_at) > julianday(?) LIMIT 1
    `);
    const upsertProblemStmt = db.prepare(`
      INSERT INTO boulder_problems (
        id,
        gym_id,
        grade_code,
        grade_label,
        nominal_v,
        effective_v,
        wall_angle,
        styles_json,
        techniques_json,
        status,
        first_seen_at,
        created_at,
        updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        gym_id = excluded.gym_id,
        grade_code = excluded.grade_code,
        grade_label = excluded.grade_label,
        nominal_v = excluded.nominal_v,
        effective_v = excluded.effective_v,
        wall_angle = excluded.wall_angle,
        styles_json = excluded.styles_json,
        techniques_json = excluded.techniques_json,
        status = excluded.status,
        updated_at = excluded.updated_at
    `);

    for (const problem of payload.problems) {
      const problemGymId = problem.gymId ?? payload.session.gymId;
      const gym = requireGym(problemGymId);
      const nominalV = resolveNominalV(problem.nominalV, problem.gradeCode, gym);
      const effectiveV =
        problem.effectiveV !== undefined
          ? problem.effectiveV
          : nominalV !== null
            ? nominalV + gym.hardnessOffset
            : null;

      const existingProblem = checkProblemStmt.get(problem.id) as
        | { id: string }
        | undefined;
      if (existingProblem) {
        if (hasNewerSession.get(problem.id, payload.session.id, payload.session.startedAt)) {
          continue;
        }
        problemsUpdated += 1;
      } else {
        problemsCreated += 1;
      }

      upsertProblemStmt.run(
        problem.id,
        problemGymId,
        problem.gradeCode,
        problem.gradeLabel,
        nominalV,
        effectiveV,
        problem.wallAngle,
        JSON.stringify(problem.styles),
        JSON.stringify(problem.techniques),
        problem.status,
        problem.firstSeenAt ?? payload.session.startedAt,
        now,
        now
      );
    }

    let attemptsCreated = 0;
    let attemptsUpdated = 0;

    const checkAttemptStmt = db.prepare(
      "SELECT id FROM climb_attempts WHERE id = ?"
    );
    const upsertAttemptStmt = db.prepare(`
      INSERT INTO climb_attempts (
        id,
        session_id,
        problem_id,
        attempt_bucket,
        attempt_count,
        result,
        is_continuation,
        recorded_at,
        undone_at,
        created_at,
        updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        session_id = excluded.session_id,
        problem_id = excluded.problem_id,
        attempt_bucket = excluded.attempt_bucket,
        attempt_count = excluded.attempt_count,
        result = excluded.result,
        is_continuation = excluded.is_continuation,
        recorded_at = excluded.recorded_at,
        undone_at = excluded.undone_at,
        updated_at = excluded.updated_at
    `);

    for (const attempt of payload.attempts) {
      const targetProblem = checkProblemStmt.get(attempt.problemId) as
        | { id: string }
        | undefined;
      if (!targetProblem) {
        throw new BadRequestError(`Unknown problemId: ${attempt.problemId}`);
      }

      const existingAttempt = checkAttemptStmt.get(attempt.id) as
        | { id: string }
        | undefined;
      if (existingAttempt) {
        attemptsUpdated += 1;
      } else {
        attemptsCreated += 1;
      }

      upsertAttemptStmt.run(
        attempt.id,
        payload.session.id,
        attempt.problemId,
        attempt.attemptBucket,
        attempt.attemptCount ?? null,
        attempt.result,
        attempt.isContinuation ? 1 : 0,
        attempt.recordedAt,
        attempt.undoneAt ?? null,
        now,
        now
      );
    }

    db.exec("COMMIT;");
    return {
      ok: true,
      sessionId: payload.session.id,
      stats: {
        session: sessionAction,
        problemsCreated,
        problemsUpdated,
        attemptsCreated,
        attemptsUpdated,
      },
    };
  } catch (error) {
    try {
      db.exec("ROLLBACK;");
    } catch {
      // Ignore rollback errors if not in transaction.
    }
    throw error;
  }
}

interface SessionSummaryRow {
  id: string;
  gym_id: string;
  gym_name: string;
  gym_brand: string | null;
  gym_branch_name: string | null;
  started_at: string;
  ended_at: string | null;
  duration_sec: number | null;
  warmup_duration_sec: number | null;
  avg_hr: number | null;
  max_hr: number | null;
  active_kcal: number | null;
  hr_zones_json: string | null;
  srpe: number | null;
  notes: string | null;
  source: string;
  sync_version: number;
  active_attempt_count: number;
  total_attempt_count: number;
  created_at: string;
  updated_at: string;
}

function mapSessionSummary(row: SessionSummaryRow): SessionSummary {
  return {
    id: row.id,
    gymId: row.gym_id,
    gymName: row.gym_name,
    gymBrand: row.gym_brand,
    gymBranchName: row.gym_branch_name,
    startedAt: row.started_at,
    endedAt: row.ended_at,
    durationSec: row.duration_sec,
    warmupDurationSec: row.warmup_duration_sec,
    avgHr: row.avg_hr,
    maxHr: row.max_hr,
    activeKcal: row.active_kcal,
    hrZones: row.hr_zones_json
      ? (JSON.parse(row.hr_zones_json) as Record<string, number>)
      : null,
    srpe: row.srpe,
    notes: row.notes,
    source: row.source,
    syncVersion: row.sync_version,
    activeAttemptCount: row.active_attempt_count,
    totalAttemptCount: row.total_attempt_count,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function listSessions(db: DatabaseSync): SessionSummary[] {
  const rows = db
    .prepare(`
      SELECT
        s.*,
        g.name AS gym_name,
        g.brand AS gym_brand,
        g.branch_name AS gym_branch_name,
        SUM(CASE WHEN ca.id IS NOT NULL AND ca.undone_at IS NULL THEN 1 ELSE 0 END) AS active_attempt_count,
        COUNT(ca.id) AS total_attempt_count
      FROM sessions s
      JOIN gyms g ON g.id = s.gym_id
      LEFT JOIN climb_attempts ca ON ca.session_id = s.id
      GROUP BY s.id
      ORDER BY s.started_at DESC
    `)
    .all() as unknown as SessionSummaryRow[];

  return rows.map(mapSessionSummary);
}

interface SessionAttemptRow {
  id: string;
  session_id: string;
  problem_id: string;
  attempt_bucket: AttemptBucket;
  attempt_count: number | null;
  result: AttemptResult;
  is_continuation: number;
  recorded_at: string;
  undone_at: string | null;
  p_gym_id: string;
  grade_code: string;
  grade_label: string;
  nominal_v: number | null;
  effective_v: number | null;
  wall_angle: WallAngle;
  styles_json: string;
  techniques_json: string;
  status: ProblemStatus;
  first_seen_at: string;
}

export function getSessionDetail(
  db: DatabaseSync,
  sessionId: string
): SessionDetail | null {
  const summaryRow = db
    .prepare(`
      SELECT
        s.*,
        g.name AS gym_name,
        g.brand AS gym_brand,
        g.branch_name AS gym_branch_name,
        SUM(CASE WHEN ca.id IS NOT NULL AND ca.undone_at IS NULL THEN 1 ELSE 0 END) AS active_attempt_count,
        COUNT(ca.id) AS total_attempt_count
      FROM sessions s
      JOIN gyms g ON g.id = s.gym_id
      LEFT JOIN climb_attempts ca ON ca.session_id = s.id
      WHERE s.id = ?
      GROUP BY s.id
    `)
    .get(sessionId) as unknown as SessionSummaryRow | undefined;

  if (!summaryRow) {
    return null;
  }

  const attemptRows = db
    .prepare(`
      SELECT
        ca.id,
        ca.session_id,
        ca.problem_id,
        ca.attempt_bucket,
        ca.attempt_count,
        ca.result,
        ca.is_continuation,
        ca.recorded_at,
        ca.undone_at,
        bp.gym_id AS p_gym_id,
        bp.grade_code,
        bp.grade_label,
        bp.nominal_v,
        bp.effective_v,
        bp.wall_angle,
        bp.styles_json,
        bp.techniques_json,
        bp.status,
        bp.first_seen_at
      FROM climb_attempts ca
      JOIN boulder_problems bp ON bp.id = ca.problem_id
      WHERE ca.session_id = ?
      ORDER BY ca.recorded_at ASC
    `)
    .all(sessionId) as unknown as SessionAttemptRow[];

  return {
    ...mapSessionSummary(summaryRow),
    attempts: attemptRows.map((row) => ({
      id: row.id,
      sessionId: row.session_id,
      problemId: row.problem_id,
      attemptBucket: row.attempt_bucket,
      attemptCount: row.attempt_count,
      result: row.result,
      isContinuation: row.is_continuation === 1,
      recordedAt: row.recorded_at,
      undoneAt: row.undone_at,
      problem: {
        id: row.problem_id,
        gymId: row.p_gym_id,
        gradeCode: row.grade_code,
        gradeLabel: row.grade_label,
        nominalV: row.nominal_v,
        effectiveV: row.effective_v,
        wallAngle: row.wall_angle,
        styles: JSON.parse(row.styles_json) as ClimbStyle[],
        techniques: JSON.parse(row.techniques_json) as ClimbTechnique[],
        status: row.status,
        firstSeenAt: row.first_seen_at,
      },
    })),
  };
}
