import type { DatabaseSync } from "node:sqlite";
import { Hono } from "hono";
import { z, ZodError } from "zod";
import { getCurrentMigrationVersion } from "./db/database.js";
import {
  AppError,
  createGym,
  getGymById,
  getSessionDetail,
  listGyms,
  listProblems,
  listSessions,
  NotFoundError,
  syncSession,
  updateGym,
  type SessionDetail,
} from "./db/repositories.js";
import {
  gymCreateSchema,
  gymUpdateSchema,
  syncSessionPayloadSchema,
} from "./domain/schemas.js";
import { PROBLEM_STATUSES } from "./domain/vocabulary.js";
import { renderInspectPage } from "./web/inspect-page.js";

const problemsQuerySchema = z.object({
  gymId: z.string().trim().min(1).optional(),
  status: z.enum(PROBLEM_STATUSES).optional(),
});

export function createApp(db: DatabaseSync): Hono {
  const app = new Hono();

  app.onError((err, c) => {
    if (err instanceof ZodError) {
      return c.json(
        {
          ok: false,
          error: "Validation error",
          issues: err.issues.map((issue) => ({
            path: issue.path.join("."),
            message: issue.message,
          })),
        },
        400
      );
    }

    if (err instanceof AppError) {
      return c.json(
        { ok: false, error: err.message },
        err.statusCode as 400 | 404 | 409
      );
    }

    const message = err instanceof Error ? err.message : "Internal server error";
    return c.json({ ok: false, error: message }, 500);
  });

  app.get("/api/health", (c) => {
    return c.json({
      ok: true,
      db: "ready",
      migrationVersion: getCurrentMigrationVersion(db),
    });
  });

  app.get("/api/gyms", (c) => {
    return c.json({ ok: true, gyms: listGyms(db) });
  });

  app.post("/api/gyms", async (c) => {
    const body = await c.req.json();
    const input = gymCreateSchema.parse(body);
    const gym = createGym(db, input);
    return c.json({ ok: true, gym }, 201);
  });

  app.put("/api/gyms/:id", async (c) => {
    const id = c.req.param("id");
    const body = await c.req.json();
    const input = gymUpdateSchema.parse(body);
    const gym = updateGym(db, id, input);
    return c.json({ ok: true, gym });
  });

  app.post("/api/sync/session", async (c) => {
    const body = await c.req.json();
    const payload = syncSessionPayloadSchema.parse(body);
    const result = syncSession(db, payload);
    return c.json(result);
  });

  app.get("/api/problems", (c) => {
    const query = problemsQuerySchema.parse({
      gymId: c.req.query("gymId"),
      status: c.req.query("status"),
    });
    return c.json({ ok: true, problems: listProblems(db, query) });
  });

  app.get("/api/sessions", (c) => {
    return c.json({ ok: true, sessions: listSessions(db) });
  });

  app.get("/api/sessions/:id", (c) => {
    const id = c.req.param("id");
    const session = getSessionDetail(db, id);
    if (!session) {
      throw new NotFoundError(`Session not found: ${id}`);
    }
    return c.json({ ok: true, session });
  });

  app.get("/", (c) => {
    const gyms = listGyms(db);
    const summaries = listSessions(db);
    const sessions: SessionDetail[] = summaries
      .map((item) => getSessionDetail(db, item.id))
      .filter((item): item is SessionDetail => item !== null);
    const html = renderInspectPage({
      migrationVersion: getCurrentMigrationVersion(db),
      gyms,
      sessions,
    });
    return c.html(html);
  });

  return app;
}
