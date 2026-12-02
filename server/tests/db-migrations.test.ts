import type { DatabaseSync } from "node:sqlite";
import { afterEach, describe, expect, it } from "vitest";
import {
  getCurrentMigrationVersion,
  openDatabase,
  runMigrations,
  seedDefaultGyms,
} from "../src/db/database.js";
import { listGyms, updateGym } from "../src/db/repositories.js";

const dbs: DatabaseSync[] = [];

function createTestDb(): DatabaseSync {
  const db = openDatabase(":memory:");
  dbs.push(db);
  return db;
}

afterEach(() => {
  while (dbs.length > 0) {
    dbs.pop()?.close();
  }
});

describe("SQLite migrations and gym seeds (AC-1)", () => {
  it("creates all 4 core tables, records migration version, and seeds 3 confirmed gyms", () => {
    const db = createTestDb();

    const tables = db
      .prepare(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name ASC"
      )
      .all() as Array<{ name: string }>;

    expect(tables.map((t) => t.name)).toEqual([
      "boulder_problems",
      "climb_attempts",
      "gyms",
      "schema_migrations",
      "sessions",
    ]);

    expect(getCurrentMigrationVersion(db)).toBe("0001_init");

    const gyms = listGyms(db);
    expect(gyms.map((g) => g.id).sort()).toEqual([
      "banana-template",
      "upper-template",
      "yanlang",
    ]);

    const yanlang = gyms.find((g) => g.id === "yanlang")!;
    expect(yanlang.gradeBands).toHaveLength(8);
    expect(yanlang.gradeBands[0]?.label).toBe("粉 (V0-V1)");
    expect(yanlang.gradeBands[7]?.label).toBe("黑 (V7-V7+)");
    expect(yanlang.gradeBands[0]?.nominalVMin).toBe(0);
    expect(yanlang.gradeBands[7]?.nominalVMax).toBe(8);

    const upper = gyms.find((g) => g.id === "upper-template")!;
    expect(upper.gradeBands.map((b) => b.colorName)).toEqual([
      "白",
      "粉",
      "绿",
      "黄",
      "棕",
      "红",
      "紫",
      "深绿",
      "蓝",
      "黑",
    ]);
    expect(upper.gradeBands.every((b) => b.nominalVMin === null)).toBe(true);

    const banana = gyms.find((g) => g.id === "banana-template")!;
    expect(banana.gradeBands.map((b) => b.label)).toEqual([
      "灰 (0)",
      "粉 (1-2)",
      "红 (3-4)",
      "黄 (5-6)",
      "绿 (7-8)",
      "蓝 (9-10)",
      "紫 (11-12)",
      "黑 (13-20)",
    ]);
    expect(banana.gradeBands.every((b) => b.nominalVMin === null && b.nominalVMax === null)).toBe(
      true
    );
  });

  it("re-runs migrations and seeds idempotently without overwriting gym updates", () => {
    const db = createTestDb();
    updateGym(db, "yanlang", { hardnessOffset: 0.5, notes: "已校准" });

    runMigrations(db);
    seedDefaultGyms(db);

    const after = listGyms(db).find((g) => g.id === "yanlang")!;
    expect(after.hardnessOffset).toBe(0.5);
    expect(after.notes).toBe("已校准");
    expect(listGyms(db)).toHaveLength(3);
  });

  it("enforces foreign key and CHECK constraints on SQLite tables", () => {
    const db = createTestDb();
    const now = new Date().toISOString();

    expect(() =>
      db
        .prepare(
          "INSERT INTO sessions (id, gym_id, started_at, srpe, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)"
        )
        .run("s-bad-fk", "nonexistent-gym", now, 5, now, now)
    ).toThrow();

    expect(() =>
      db
        .prepare(
          "INSERT INTO sessions (id, gym_id, started_at, srpe, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)"
        )
        .run("s-bad-srpe", "yanlang", now, 11, now, now)
    ).toThrow();

    expect(() =>
      db
        .prepare(
          "INSERT INTO boulder_problems (id, gym_id, grade_code, grade_label, wall_angle, first_seen_at, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)"
        )
        .run("p-bad-angle", "yanlang", "red", "红", "ceiling", now, now, now)
    ).toThrow();
  });
});
