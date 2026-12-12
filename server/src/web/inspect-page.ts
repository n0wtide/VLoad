import type { GymRecord, SessionDetail } from "../db/repositories.js";
import {
  ATTEMPT_BUCKET_LABELS,
  ATTEMPT_RESULT_LABELS,
  CLIMB_STYLE_LABELS,
  CLIMB_TECHNIQUE_LABELS,
  WALL_ANGLE_LABELS,
} from "../domain/vocabulary.js";

function escapeHtml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function formatDuration(seconds: number | null): string {
  if (seconds === null) {
    return "—";
  }
  const mins = Math.floor(seconds / 60);
  const secs = seconds % 60;
  return `${mins}m ${secs.toString().padStart(2, "0")}s`;
}

function formatNumber(value: number | null, suffix = ""): string {
  if (value === null) {
    return "—";
  }
  const rounded = Number.isInteger(value) ? String(value) : value.toFixed(1);
  return `${rounded}${suffix}`;
}

export function renderInspectPage(params: {
  migrationVersion: string | null;
  gyms: GymRecord[];
  sessions: SessionDetail[];
}): string {
  const { migrationVersion, gyms, sessions } = params;
  const gymById = new Map(gyms.map((gym) => [gym.id, gym]));

  const gymCards = gyms
    .map((gym) => {
      const coords =
        gym.latitude !== null && gym.longitude !== null
          ? `WGS-84: ${gym.latitude.toFixed(6)}, ${gym.longitude.toFixed(6)} (r=${gym.geofenceRadiusM}m)`
          : "未录入坐标";
      const offsetText =
        gym.hardnessOffset === 0
          ? "0.0"
          : `${gym.hardnessOffset > 0 ? "+" : ""}${gym.hardnessOffset.toFixed(1)}`;
      const bandsHtml = gym.gradeBands
        .slice()
        .sort((a, b) => a.sortOrder - b.sortOrder)
        .map(
          (band) =>
            `<span class="pill" style="background:${escapeHtml(band.colorHex)};color:${escapeHtml(band.textColorHex)};border:1px solid rgba(15,23,42,0.18)">${escapeHtml(band.label)}</span>`
        )
        .join("");

      return `
        <article class="card">
          <div class="card-head">
            <div>
              <h3>${escapeHtml(gym.name)}</h3>
              <p class="meta">ID: <code>${escapeHtml(gym.id)}</code> · 品牌: ${escapeHtml(gym.brand ?? "独立馆")} · 分店: ${escapeHtml(gym.branchName ?? "—")}</p>
            </div>
            <span class="badge">硬度偏移 ${escapeHtml(offsetText)}</span>
          </div>
          <p class="meta">位置: ${escapeHtml(coords)}</p>
          ${gym.notes ? `<p class="notes">${escapeHtml(gym.notes)}</p>` : ""}
          <div class="band-row">${bandsHtml}</div>
        </article>
      `;
    })
    .join("");

  const sessionBlocks =
    sessions.length === 0
      ? `<div class="empty">暂无训练场次。可运行 <code>npm run sim:sync</code> 或通过 <code>POST /api/sync/session</code> 推送模拟数据。</div>`
      : sessions
          .map((session) => {
            const gym = gymById.get(session.gymId);
            const bandColorMap = new Map(
              (gym?.gradeBands ?? []).map((band) => [band.code, band])
            );

            const attemptsRows =
              session.attempts.length === 0
                ? `<tr><td colspan="6" class="meta">本场次暂无攀爬明细</td></tr>`
                : session.attempts
                    .map((attempt) => {
                      const band = bandColorMap.get(attempt.problem.gradeCode);
                      const badgeStyle = band
                        ? `background:${escapeHtml(band.colorHex)};color:${escapeHtml(band.textColorHex)};border:1px solid rgba(15,23,42,0.18)`
                        : "background:#e2e8f0;color:#0f172a";
                      const stylesText = attempt.problem.styles
                        .map((item) => CLIMB_STYLE_LABELS[item] ?? item)
                        .join(" · ");
                      const techsText = attempt.problem.techniques
                        .map((item) => CLIMB_TECHNIQUE_LABELS[item] ?? item)
                        .join(" · ");
                      const tags = [stylesText, techsText]
                        .filter(Boolean)
                        .join(" / ");
                      const rowClass = attempt.undoneAt ? "undone-row" : "";
                      const statusNotes = [
                        attempt.isContinuation ? "接之前的" : "",
                        attempt.undoneAt ? "已撤销" : "",
                      ]
                        .filter(Boolean)
                        .join(" · ");
                      const bucketLabel =
                        attempt.result === "unfinished"
                          ? attempt.attemptCount !== null
                            ? `${attempt.attemptCount}把`
                            : (ATTEMPT_BUCKET_LABELS[attempt.attemptBucket] ??
                              attempt.attemptBucket)
                          : attempt.isContinuation &&
                              (attempt.attemptCount === 1 ||
                                (attempt.attemptCount === null &&
                                  attempt.attemptBucket === "flash"))
                            ? "1把(续)"
                            : attempt.attemptCount !== null
                              ? !attempt.isContinuation &&
                                attempt.attemptCount === 1 &&
                                attempt.attemptBucket === "flash"
                                ? "Flash"
                                : `${attempt.attemptCount}把`
                              : (ATTEMPT_BUCKET_LABELS[attempt.attemptBucket] ??
                                attempt.attemptBucket);

                      return `
                        <tr class="${rowClass}">
                          <td><span class="pill" style="${badgeStyle}">${escapeHtml(attempt.problem.gradeLabel)}</span></td>
                          <td>${escapeHtml(WALL_ANGLE_LABELS[attempt.problem.wallAngle] ?? attempt.problem.wallAngle)}</td>
                          <td>${escapeHtml(bucketLabel)}</td>
                          <td>${escapeHtml(ATTEMPT_RESULT_LABELS[attempt.result] ?? attempt.result)}</td>
                          <td>${escapeHtml(tags || "—")}</td>
                          <td class="meta">${escapeHtml(statusNotes || attempt.recordedAt)}</td>
                        </tr>
                      `;
                    })
                    .join("");

            return `
              <article class="card">
                <div class="card-head">
                  <div>
                    <h3>${escapeHtml(session.gymName)} · <span class="mono">${escapeHtml(session.startedAt)}</span></h3>
                    <p class="meta">Session ID: <code>${escapeHtml(session.id)}</code> · 来源: ${escapeHtml(session.source)} · 有效把数: ${session.activeAttemptCount}/${session.totalAttemptCount}</p>
                  </div>
                  <span class="badge srpe">sRPE: ${session.srpe !== null ? `${session.srpe}/10` : "未填"}</span>
                </div>
                <div class="metrics">
                  <span>时长: <strong>${escapeHtml(formatDuration(session.durationSec))}</strong></span>
                  <span>热身: <strong>${escapeHtml(formatDuration(session.warmupDurationSec))}</strong></span>
                  <span>平均心率: <strong>${escapeHtml(formatNumber(session.avgHr, " bpm"))}</strong></span>
                  <span>峰值心率: <strong>${escapeHtml(formatNumber(session.maxHr, " bpm"))}</strong></span>
                  <span>消耗: <strong>${escapeHtml(formatNumber(session.activeKcal, " kcal"))}</strong></span>
                </div>
                ${session.notes ? `<p class="notes">${escapeHtml(session.notes)}</p>` : ""}
                <table>
                  <thead>
                    <tr>
                      <th>等级色标</th>
                      <th>仰角</th>
                      <th>把数</th>
                      <th>结果</th>
                      <th>风格 / 细分</th>
                      <th>状态 / 时间</th>
                    </tr>
                  </thead>
                  <tbody>${attemptsRows}</tbody>
                </table>
              </article>
            `;
          })
          .join("");

  return `<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>VLoad 本机数据核对页</title>
  <style>
    :root {
      color-scheme: light;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "PingFang SC", "Microsoft YaHei", sans-serif;
      background: #f8fafc;
      color: #0f172a;
    }
    body { max-width: 1040px; margin: 0 auto; padding: 24px 16px 48px; line-height: 1.5; }
    header { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: baseline; gap: 12px; border-bottom: 1px solid #e2e8f0; padding-bottom: 14px; margin-bottom: 24px; }
    h1 { margin: 0; font-size: 1.5rem; }
    h2 { font-size: 1.15rem; margin: 28px 0 12px; }
    h3 { margin: 0 0 4px; font-size: 1rem; }
    .meta { color: #475569; font-size: 0.875rem; margin: 4px 0; }
    .notes { background: #f1f5f9; border-radius: 6px; padding: 8px 10px; font-size: 0.875rem; margin: 8px 0; }
    .grid { display: grid; gap: 14px; }
    .card { background: #ffffff; border: 1px solid #e2e8f0; border-radius: 10px; padding: 16px; box-shadow: 0 1px 2px rgba(15, 23, 42, 0.04); }
    .card-head { display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; flex-wrap: wrap; }
    .badge { display: inline-block; background: #e2e8f0; color: #0f172a; border-radius: 999px; padding: 3px 10px; font-size: 0.8rem; font-weight: 600; }
    .badge.srpe { background: #dbeafe; color: #1e40af; }
    .band-row { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 10px; }
    .pill { display: inline-block; border-radius: 999px; padding: 2px 9px; font-size: 0.78rem; font-weight: 600; }
    .metrics { display: flex; flex-wrap: wrap; gap: 16px; margin: 10px 0; font-size: 0.9rem; }
    table { width: 100%; border-collapse: collapse; margin-top: 10px; font-size: 0.875rem; }
    th, td { text-align: left; padding: 8px 6px; border-bottom: 1px solid #e2e8f0; }
    th { color: #475569; font-weight: 600; font-size: 0.8rem; }
    .undone-row { opacity: 0.55; text-decoration: line-through; }
    .empty { background: #ffffff; border: 1px dashed #cbd5e1; border-radius: 10px; padding: 20px; color: #475569; }
    code, .mono { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: 0.85em; }
  </style>
</head>
<body>
  <header>
    <div>
      <h1>VLoad 本机数据核对页</h1>
      <p class="meta">Schema 版本: <code>${escapeHtml(migrationVersion ?? "unknown")}</code> · 门店数: ${gyms.length} · 场次数: ${sessions.length}</p>
    </div>
    <p class="meta"><a href="/api/health">/api/health</a> · <a href="/api/gyms">/api/gyms</a> · <a href="/api/problems?status=projecting">/api/problems</a> · <a href="/api/sessions">/api/sessions</a></p>
  </header>

  <section>
    <h2>岩馆门店与难度色标（单店独立校准）</h2>
    <div class="grid">${gymCards}</div>
  </section>

  <section>
    <h2>已同步训练场次</h2>
    <div class="grid">${sessionBlocks}</div>
  </section>
</body>
</html>`;
}
