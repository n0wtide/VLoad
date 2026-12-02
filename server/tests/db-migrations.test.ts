import { readFileSync } from "node:fs";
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
  it("creates all 4 core tables, records migration version, and seeds 18 verified stores", () => {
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

    expect(getCurrentMigrationVersion(db)).toBe("0002_upper_seed_geofences");

    const gyms = listGyms(db);
    expect(gyms).toHaveLength(18);
    const smallGeofences = ["banana-sz-baoan", "banana-sz-houhai", "banana-sz-kaledo"];
    for (const gym of gyms) {
      const inZhuhai = gym.id.startsWith("banana-zh-") || gym.id === "fangchengshi-zh";
      const [minLat, maxLat, minLon, maxLon] = inZhuhai
        ? [22.1, 22.5, 113.1, 113.6]
        : [22.4, 22.9, 113.75, 114.65];
      expect(gym.latitude, gym.id).not.toBeNull();
      expect(gym.longitude, gym.id).not.toBeNull();
      expect(gym.latitude, gym.id).toBeGreaterThanOrEqual(minLat);
      expect(gym.latitude, gym.id).toBeLessThanOrEqual(maxLat);
      expect(gym.longitude, gym.id).toBeGreaterThanOrEqual(minLon);
      expect(gym.longitude, gym.id).toBeLessThanOrEqual(maxLon);
      const expectedRadius = gym.id === "upper-sz-longhua" ? 400 : smallGeofences.includes(gym.id) ? 200 : 300;
      expect(gym.geofenceRadiusM, gym.id).toBe(expectedRadius);
    }

    const yanlang = gyms.find((g) => g.id === "yanlang")!;
    expect(yanlang.gradeBands).toHaveLength(8);
    expect(yanlang.gradeBands[0]?.label).toBe("粉 (V0-V1)");
    expect(yanlang.gradeBands[7]?.label).toBe("黑 (V7-V7+)");
    expect(yanlang.gradeBands[0]?.nominalVMin).toBe(0);
    expect(yanlang.gradeBands[7]?.nominalVMax).toBe(8);

    const upper = gyms.find((g) => g.id === "upper-sz-shenkang")!;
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
    const banana = gyms.find((g) => g.id === "banana-sz-houhai")!;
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
    expect(gyms.find((g) => g.id === "banana-zh-wangjiao")!.gradeBands).toEqual(banana.gradeBands);
    for (const gym of gyms.filter((g) => g.brand === "Upper" || g.brand === "香蕉攀岩")) {
      expect(gym.gradeBands).toEqual(gym.brand === "Upper" ? upper.gradeBands : banana.gradeBands);
      for (const band of gym.gradeBands) {
        expect(band.nominalVMin).toBeNull();
        expect(band.nominalVMax).toBeNull();
      }
    }
    for (const id of ["pulan-sz-yongxinhui", "fangchengshi-zh"]) {
      const placeholder = gyms.find((g) => g.id === id)!;
      expect(placeholder.gradeBands).toEqual(yanlang.gradeBands);
      expect(placeholder.notes).toContain("待现场照片校准");
    }
  });

  it("backfills empty coordinates without overwriting custom or partial coordinates and other gym edits", () => {
    const db = createTestDb();
    updateGym(db, "yanlang", {
      latitude: null, longitude: null, geofenceRadiusM: 250, hardnessOffset: 0.5, notes: "已校准",
    });
    updateGym(db, "upper-sz-shenkang", {
      latitude: 22.55, longitude: 114, geofenceRadiusM: 190, hardnessOffset: -0.5, notes: "自定义",
    });
    updateGym(db, "banana-sz-houhai", { longitude: null, geofenceRadiusM: 175 });
    updateGym(db, "upper-sz-longhua", { latitude: null, longitude: null, geofenceRadiusM: 450 });

    runMigrations(db);
    seedDefaultGyms(db);
    seedDefaultGyms(db);

    const gyms = listGyms(db);
    expect(gyms.find((g) => g.id === "yanlang")).toMatchObject({
      latitude: 22.532898, longitude: 114.021962, geofenceRadiusM: 300, hardnessOffset: 0.5, notes: "已校准",
    });
    expect(gyms.find((g) => g.id === "upper-sz-shenkang")).toMatchObject({
      latitude: 22.55, longitude: 114, geofenceRadiusM: 190, hardnessOffset: -0.5, notes: "自定义",
    });
    expect(gyms.find((g) => g.id === "banana-sz-houhai")).toMatchObject({
      latitude: 22.519334, longitude: null, geofenceRadiusM: 175,
    });
    expect(gyms.find((g) => g.id === "upper-sz-longhua")).toMatchObject({
      latitude: 22.649187, longitude: 114.024122, geofenceRadiusM: 450,
    });
    expect(gyms).toHaveLength(18);
  });

  it("upgrades previous UPPER radii once and preserves user edits", () => {
    const changed = createTestDb();
    const customized = createTestDb();
    for (const db of [changed, customized]) {
      db.prepare("DELETE FROM schema_migrations WHERE version = ?").run("0002_upper_seed_geofences");
    }
    updateGym(changed, "upper-sz-baoan", { geofenceRadiusM: 200 });
    updateGym(changed, "upper-sz-longhua", {
      geofenceRadiusM: 300, latitude: 22.65, longitude: 114.02, notes: "现场定位",
    });
    updateGym(customized, "upper-sz-baoan", { geofenceRadiusM: 225 });
    updateGym(customized, "upper-sz-longhua", { geofenceRadiusM: 350 });
    runMigrations(changed);
    runMigrations(customized);

    expect(listGyms(changed).find((g) => g.id === "upper-sz-baoan")?.geofenceRadiusM).toBe(300);
    expect(listGyms(changed).find((g) => g.id === "upper-sz-longhua")).toMatchObject({
      geofenceRadiusM: 400, latitude: 22.65, longitude: 114.02, notes: "现场定位",
    });
    expect(listGyms(customized).find((g) => g.id === "upper-sz-baoan")?.geofenceRadiusM).toBe(225);
    expect(listGyms(customized).find((g) => g.id === "upper-sz-longhua")?.geofenceRadiusM).toBe(350);

    updateGym(changed, "upper-sz-baoan", { geofenceRadiusM: 200 });
    runMigrations(changed);
    seedDefaultGyms(changed);
    expect(listGyms(changed).find((g) => g.id === "upper-sz-baoan")?.geofenceRadiusM).toBe(200);
  });

  it("embeds the same seed JSON in both device targets", () => {
    const swift = readFileSync(new URL("../../watch/Shared/DefaultGyms.swift", import.meta.url), "utf8");
    const bundled = swift.match(/\/\/ BEGIN_SEED_GYMS_JSON\s+private static let json = #"""\r?\n([\s\S]+?)\r?\n"""#\s+\/\/ END_SEED_GYMS_JSON/);
    expect(bundled).not.toBeNull();
    const seedJson = readFileSync(new URL("../src/db/seed-gyms.json", import.meta.url), "utf8");
    expect(bundled![1]).toBe(seedJson.trimEnd());
    expect(JSON.parse(bundled![1]!)).toEqual(JSON.parse(seedJson));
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
