import type { DatabaseSync } from "node:sqlite";
import { afterEach, describe, expect, it } from "vitest";
import { createApp } from "../src/app.js";
import { openDatabase } from "../src/db/database.js";

const dbs: DatabaseSync[] = [];

function createTestContext() {
  const db = openDatabase(":memory:");
  dbs.push(db);
  const app = createApp(db);
  return { db, app };
}

afterEach(() => {
  while (dbs.length > 0) {
    dbs.pop()?.close();
  }
});

describe("Sync API, per-branch gyms, and inspect page (AC-2, AC-3, AC-4)", () => {
  it("allows the phone to restore a missing custom gym then retry a session idempotently", async () => {
    const { db, app } = createTestContext();
    const gymId = "custom-0123456789ab";
    const headers = { "content-type": "application/json" };
    const payload = {
      session: {
        id: "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee",
        gymId,
        startedAt: "2026-12-02T20:00:00+08:00",
        durationSec: 60,
        hrZones: null,
      },
    };
    const sendSession = () => app.request("/api/sync/session", {
      method: "POST", headers, body: JSON.stringify(payload),
    });

    const missing = await sendSession();
    expect(missing.status).toBe(400);
    expect(await missing.json()).toMatchObject({ error: "Unknown gymId: " + gymId });
    expect(db.prepare("SELECT COUNT(*) AS count FROM sessions").get()?.count).toBe(0);

    const { gyms } = await (await app.request("/api/gyms")).json() as {
      gyms: Array<{ id: string; gradeBands: unknown[] }>;
    };
    const gradeBands = gyms.find((gym) => gym.id === "yanlang")!.gradeBands;
    const createGym = () => app.request("/api/gyms", {
      method: "POST", headers, body: JSON.stringify({ id: gymId, name: "离线新增馆", gradeBands }),
    });
    expect((await createGym()).status).toBe(201);
    expect((await createGym()).status).toBe(409);
    expect((await sendSession()).status).toBe(200);
    expect((await sendSession()).status).toBe(200);
    expect(db.prepare("SELECT COUNT(*) AS count FROM sessions WHERE gym_id = ?").get(gymId)?.count).toBe(1);
  });

  it("AC-2: deduplicates identical sync payloads and supports in-place updates for sRPE & undo", async () => {
    const { db, app } = createTestContext();

    const sessionId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
    const problem1Id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1";
    const problem2Id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2";
    const attempt1Id = "cccccccc-cccc-4ccc-8ccc-ccccccccccc1";
    const attempt2Id = "cccccccc-cccc-4ccc-8ccc-ccccccccccc2";

    const payload = {
      session: {
        id: sessionId,
        gymId: "yanlang",
        startedAt: "2026-12-02T19:00:00+08:00",
        endedAt: "2026-12-02T20:10:00+08:00",
        durationSec: 4200,
        warmupDurationSec: 480,
        avgHr: 132.5,
        maxHr: 171,
        activeKcal: 390,
        srpe: null,
        notes: "第一次同步",
        source: "watch",
      },
      problems: [
        {
          id: problem1Id,
          gradeCode: "orange",
          gradeLabel: "橙 (V3-V4)",
          wallAngle: "slight_overhang",
          styles: ["technique", "balance"],
          techniques: ["crimp"],
          status: "sent",
        },
        {
          id: problem2Id,
          gradeCode: "red",
          gradeLabel: "红 (V4-V5)",
          wallAngle: "roof",
          styles: ["power"],
          techniques: ["shoulder_back", "tension"],
          status: "projecting",
        },
      ],
      attempts: [
        {
          id: attempt1Id,
          problemId: problem1Id,
          attemptBucket: "flash",
          result: "sent",
          isContinuation: false,
          recordedAt: "2026-12-02T19:20:00+08:00",
        },
        {
          id: attempt2Id,
          problemId: problem2Id,
          attemptBucket: "project",
          result: "unfinished",
          isContinuation: true,
          recordedAt: "2026-12-02T19:45:00+08:00",
        },
      ],
    };

    const res1 = await app.request("/api/sync/session", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    expect(res1.status).toBe(200);
    expect(await res1.json()).toEqual({
      ok: true,
      sessionId,
      stats: {
        session: "created",
        problemsCreated: 2,
        problemsUpdated: 0,
        attemptsCreated: 2,
        attemptsUpdated: 0,
      },
    });

    // Second identical push must produce 0 duplicate rows.
    const res2 = await app.request("/api/sync/session", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    expect(res2.status).toBe(200);
    expect(await res2.json()).toEqual({
      ok: true,
      sessionId,
      stats: {
        session: "updated",
        problemsCreated: 0,
        problemsUpdated: 2,
        attemptsCreated: 0,
        attemptsUpdated: 2,
      },
    });

    const sessionCount = (
      db.prepare("SELECT COUNT(*) AS cnt FROM sessions").get() as { cnt: number }
    ).cnt;
    const problemCount = (
      db.prepare("SELECT COUNT(*) AS cnt FROM boulder_problems").get() as {
        cnt: number;
      }
    ).cnt;
    const attemptCount = (
      db.prepare("SELECT COUNT(*) AS cnt FROM climb_attempts").get() as {
        cnt: number;
      }
    ).cnt;
    expect(sessionCount).toBe(1);
    expect(problemCount).toBe(2);
    expect(attemptCount).toBe(2);

    // Third push updates sRPE, Page 2 tags, and soft-undoes attempt #2.
    const updatedPayload = {
      ...payload,
      session: {
        ...payload.session,
        srpe: 8,
        notes: "补录 sRPE",
      },
      problems: [
        payload.problems[0],
        {
          ...payload.problems[1],
          styles: ["power", "endurance"],
          status: "sent",
        },
      ],
      attempts: [
        payload.attempts[0],
        {
          ...payload.attempts[1],
          undoneAt: "2026-12-02T19:46:00+08:00",
        },
      ],
    };

    const res3 = await app.request("/api/sync/session", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(updatedPayload),
    });
    expect(res3.status).toBe(200);

    const detailRes = await app.request(`/api/sessions/${sessionId}`);
    expect(detailRes.status).toBe(200);
    const detailJson = (await detailRes.json()) as {
      session: {
        srpe: number;
        activeAttemptCount: number;
        totalAttemptCount: number;
        attempts: Array<{ undoneAt: string | null; problem: { styles: string[] } }>;
      };
    };
    expect(detailJson.session.srpe).toBe(8);
    expect(detailJson.session.activeAttemptCount).toBe(1);
    expect(detailJson.session.totalAttemptCount).toBe(2);
    expect(detailJson.session.attempts[1]?.undoneAt).toBe(
      "2026-12-02T19:46:00+08:00"
    );
    expect(detailJson.session.attempts[1]?.problem.styles).toEqual([
      "power",
      "endurance",
    ]);

    // Validation guards: >2 styles or invalid srpe rejected with 400.
    const invalidRes = await app.request("/api/sync/session", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        ...payload,
        problems: [
          {
            ...payload.problems[0],
            styles: ["power", "balance", "technique"],
          },
        ],
      }),
    });
    expect(invalidRes.status).toBe(400);
  });

  it("AC-3: keeps per-branch gym coordinates and hardnessOffset isolated within the same chain brand", async () => {
    const { app } = createTestContext();

    const gymsRes = await app.request("/api/gyms");
    const gymsBody = (await gymsRes.json()) as {
      gyms: Array<{ id: string; gradeBands: unknown[] }>;
    };
    const upperTemplate = gymsBody.gyms.find((g) => g.id === "upper-sz-shenkang")!;

    const branch1Res = await app.request("/api/gyms", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        id: "upper-branch-a",
        name: "Upper 攀岩（A店）",
        brand: "Upper",
        branchName: "A店",
        latitude: 22.5431,
        longitude: 114.0579,
        hardnessOffset: 0.5,
        gradeBands: upperTemplate.gradeBands,
      }),
    });
    expect(branch1Res.status).toBe(201);

    const branch2Res = await app.request("/api/gyms", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        id: "upper-branch-b",
        name: "Upper 攀岩（B店）",
        brand: "Upper",
        branchName: "B店",
        latitude: 22.521,
        longitude: 113.934,
        hardnessOffset: -0.5,
        gradeBands: upperTemplate.gradeBands,
      }),
    });
    expect(branch2Res.status).toBe(201);

    // Updating branch A must not affect branch B.
    const updateARes = await app.request("/api/gyms/upper-branch-a", {
      method: "PUT",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ hardnessOffset: 1.0 }),
    });
    expect(updateARes.status).toBe(200);

    const listAfter = (await (await app.request("/api/gyms")).json()) as {
      gyms: Array<{ id: string; hardnessOffset: number; latitude: number | null }>;
    };
    const branchA = listAfter.gyms.find((g) => g.id === "upper-branch-a")!;
    const branchB = listAfter.gyms.find((g) => g.id === "upper-branch-b")!;
    expect(branchA.hardnessOffset).toBe(1.0);
    expect(branchB.hardnessOffset).toBe(-0.5);
    expect(branchA.latitude).not.toBe(branchB.latitude);
  });

  it("AC-4: renders minimal inspection HTML page with confirmed gym color scales and synced sessions", async () => {
    const { app } = createTestContext();

    const syncRes = await app.request("/api/sync/session", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        session: {
          id: "dddddddd-dddd-4ddd-8ddd-dddddddddddd",
          gymId: "banana-sz-houhai",
          startedAt: "2026-12-02T20:00:00+08:00",
          durationSec: 3600,
          avgHr: 129,
          maxHr: 162,
          srpe: 6,
        },
        problems: [
          {
            id: "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee",
            gradeCode: "yellow",
            gradeLabel: "黄 (5-6)",
            wallAngle: "vertical",
            styles: ["coordination"],
            techniques: ["sloper"],
            status: "sent",
          },
        ],
        attempts: [
          {
            id: "ffffffff-ffff-4fff-8fff-ffffffffffff",
            problemId: "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee",
            attemptBucket: "3",
            result: "sent",
            recordedAt: "2026-12-02T20:10:00+08:00",
          },
        ],
      }),
    });
    expect(syncRes.status).toBe(200);

    const htmlRes = await app.request("/");
    expect(htmlRes.status).toBe(200);
    expect(htmlRes.headers.get("content-type")).toContain("text/html");
    const html = await htmlRes.text();
    expect(html).toContain("粉 (V0-V1)");
    expect(html).toContain("深绿");
    expect(html).toContain("灰 (0)");
    expect(html).toContain("黑 (13-20)");
    expect(html).toContain("sRPE: 6/10");
    expect(html).toContain("黄 (5-6)");
    expect(html).toContain("直壁");
  });
});
