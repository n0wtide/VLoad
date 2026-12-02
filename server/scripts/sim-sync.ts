import assert from "node:assert/strict";

const baseUrl = (process.env.VLOAD_BASE_URL ?? "http://127.0.0.1:8787").replace(
  /\/$/,
  ""
);

const sessionId = "11111111-1111-4111-8111-111111111111";
const problem1Id = "22222222-2222-4222-8222-222222222221";
const problem2Id = "22222222-2222-4222-8222-222222222222";
const attempt1Id = "33333333-3333-4333-8333-333333333331";
const attempt2Id = "33333333-3333-4333-8333-333333333332";

async function postSync(payload: unknown) {
  const response = await fetch(`${baseUrl}/api/sync/session`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(payload),
  });
  const json = (await response.json()) as Record<string, unknown>;
  assert.equal(
    response.status,
    200,
    `Expected 200 from /api/sync/session, got ${response.status}: ${JSON.stringify(json)}`
  );
  return json;
}

async function main() {
  const healthRes = await fetch(`${baseUrl}/api/health`);
  assert.equal(healthRes.status, 200, "Health endpoint must return 200");

  const basePayload = {
    session: {
      id: sessionId,
      gymId: "yanlang",
      startedAt: "2026-12-02T19:00:00+08:00",
      endedAt: "2026-12-02T20:15:00+08:00",
      durationSec: 4500,
      warmupDurationSec: 600,
      avgHr: 128.4,
      maxHr: 166,
      activeKcal: 420,
      srpe: null,
      notes: "Slice 1 模拟场次",
      source: "sim",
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
        firstSeenAt: "2026-12-02T19:15:00+08:00",
      },
      {
        id: problem2Id,
        gradeCode: "red",
        gradeLabel: "红 (V4-V5)",
        wallAngle: "steep_overhang",
        styles: ["power"],
        techniques: ["shoulder_back", "tension"],
        status: "projecting",
        firstSeenAt: "2026-12-02T19:35:00+08:00",
      },
    ],
    attempts: [
      {
        id: attempt1Id,
        problemId: problem1Id,
        attemptBucket: "2",
        result: "sent",
        isContinuation: false,
        recordedAt: "2026-12-02T19:18:00+08:00",
      },
      {
        id: attempt2Id,
        problemId: problem2Id,
        attemptBucket: "project",
        result: "unfinished",
        isContinuation: false,
        recordedAt: "2026-12-02T19:42:00+08:00",
      },
    ],
  };

  const firstPush = await postSync(basePayload);
  console.log("Push 1:", JSON.stringify(firstPush));

  const secondPush = (await postSync(basePayload)) as {
    stats: {
      session: string;
      problemsCreated: number;
      problemsUpdated: number;
      attemptsCreated: number;
      attemptsUpdated: number;
    };
  };
  console.log("Push 2:", JSON.stringify(secondPush));
  assert.equal(secondPush.stats.session, "updated");
  assert.equal(secondPush.stats.problemsCreated, 0);
  assert.equal(secondPush.stats.attemptsCreated, 0);

  const thirdPayload = {
    ...basePayload,
    session: {
      ...basePayload.session,
      srpe: 7,
      notes: "Slice 1 模拟场次（已补录 sRPE）",
    },
    attempts: [
      basePayload.attempts[0],
      {
        ...basePayload.attempts[1],
        undoneAt: "2026-12-02T19:43:00+08:00",
      },
    ],
  };

  const thirdPush = await postSync(thirdPayload);
  console.log("Push 3:", JSON.stringify(thirdPush));

  const detailRes = await fetch(`${baseUrl}/api/sessions/${sessionId}`);
  assert.equal(detailRes.status, 200);
  const detailJson = (await detailRes.json()) as {
    session: {
      srpe: number;
      activeAttemptCount: number;
      totalAttemptCount: number;
    };
  };
  assert.equal(detailJson.session.srpe, 7);
  assert.equal(detailJson.session.activeAttemptCount, 1);
  assert.equal(detailJson.session.totalAttemptCount, 2);

  const htmlRes = await fetch(`${baseUrl}/`);
  assert.equal(htmlRes.status, 200);
  const html = await htmlRes.text();
  assert.ok(html.includes("岩浪"), "HTML page must include gym name");
  assert.ok(html.includes("sRPE: 7/10"), "HTML page must include sRPE");
  console.log("sim-sync passed: idempotency, in-place sRPE/undo update, and GET / verified.");
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
