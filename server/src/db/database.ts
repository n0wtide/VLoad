import fs from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath } from "node:url";
import { gymCreateSchema, type GymCreateInput } from "../domain/schemas.js";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const MIGRATIONS_DIR = path.resolve(__dirname, "../../migrations");
const SEED_GYMS_PATH = path.resolve(__dirname, "./seed-gyms.json");

export function openDatabase(dbPath: string): DatabaseSync {
  const isMemory = dbPath === ":memory:" || dbPath.startsWith("file::memory:");
  if (!isMemory) {
    fs.mkdirSync(path.dirname(path.resolve(dbPath)), { recursive: true });
  }

  const db = new DatabaseSync(dbPath);
  db.exec("PRAGMA foreign_keys = ON;");
  if (!isMemory) {
    db.exec("PRAGMA journal_mode = WAL;");
  }

  runMigrations(db);
  seedDefaultGyms(db);
  return db;
}

export function runMigrations(db: DatabaseSync): void {
  db.exec(`
    CREATE TABLE IF NOT EXISTS schema_migrations (
      version TEXT PRIMARY KEY,
      applied_at TEXT NOT NULL
    );
  `);

  const appliedRows = db
    .prepare("SELECT version FROM schema_migrations")
    .all() as Array<{ version: string }>;
  const applied = new Set(appliedRows.map((row) => row.version));

  const files = fs
    .readdirSync(MIGRATIONS_DIR)
    .filter((file) => file.endsWith(".sql"))
    .sort((a, b) => a.localeCompare(b));

  const insertMigration = db.prepare(
    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?)"
  );

  for (const file of files) {
    const version = file.replace(/\.sql$/, "");
    if (applied.has(version)) {
      continue;
    }

    const sql = fs.readFileSync(path.join(MIGRATIONS_DIR, file), "utf8");
    const now = new Date().toISOString();

    db.exec("BEGIN IMMEDIATE;");
    try {
      db.exec(sql);
      insertMigration.run(version, now);
      db.exec("COMMIT;");
    } catch (error) {
      try {
        db.exec("ROLLBACK;");
      } catch {
        // Ignore rollback failure when no transaction is active.
      }
      throw error;
    }
  }
}

export function seedDefaultGyms(db: DatabaseSync): void {
  const raw = fs.readFileSync(SEED_GYMS_PATH, "utf8");
  const parsed = JSON.parse(raw) as unknown[];
  const gyms: GymCreateInput[] = parsed.map((item) => gymCreateSchema.parse(item));

  const now = new Date().toISOString();
  const stmt = db.prepare(`
    INSERT OR IGNORE INTO gyms (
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
  `);

  // Migration 0002 updates deployed UPPER seed radii if they still equal the former defaults.
  // Coordinate backfill can also upgrade the older 250 m default, while keeping custom radii.
  const backfillCoordinates = db.prepare(`
    UPDATE gyms
    SET latitude = ?, longitude = ?,
        geofence_radius_m = CASE WHEN geofence_radius_m = 250 THEN ? ELSE geofence_radius_m END
    WHERE id = ? AND latitude IS NULL AND longitude IS NULL
  `);

  for (const gym of gyms) {
    stmt.run(
      gym.id,
      gym.name,
      gym.brand ?? null,
      gym.branchName ?? null,
      gym.latitude ?? null,
      gym.longitude ?? null,
      gym.geofenceRadiusM,
      JSON.stringify(gym.gradeBands),
      gym.hardnessOffset,
      gym.notes ?? null,
      now,
      now
    );
    if (gym.latitude != null && gym.longitude != null) {
      backfillCoordinates.run(gym.latitude, gym.longitude, gym.geofenceRadiusM, gym.id);
    }
  }
}

export function getCurrentMigrationVersion(db: DatabaseSync): string | null {
  const row = db
    .prepare("SELECT version FROM schema_migrations ORDER BY version DESC LIMIT 1")
    .get() as { version: string } | undefined;
  return row?.version ?? null;
}
