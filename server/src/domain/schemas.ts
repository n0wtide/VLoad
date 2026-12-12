import { z } from "zod";
import {
  ATTEMPT_BUCKETS,
  ATTEMPT_RESULTS,
  CLIMB_STYLES,
  CLIMB_TECHNIQUES,
  PROBLEM_STATUSES,
  WALL_ANGLES,
} from "./vocabulary.js";

const isoTimestampSchema = z
  .string()
  .min(1)
  .refine((value) => !Number.isNaN(Date.parse(value)), {
    message: "must be a valid ISO-8601 timestamp",
  });

export const gradeBandSchema = z.object({
  code: z.string().trim().min(1),
  colorName: z.string().trim().min(1),
  gymGradeLabel: z.string().trim().min(1).nullable(),
  label: z.string().trim().min(1),
  colorHex: z.string().regex(/^#[0-9a-fA-F]{6}$/),
  textColorHex: z.string().regex(/^#[0-9a-fA-F]{6}$/),
  nominalVMin: z.number().nullable(),
  nominalVMax: z.number().nullable(),
  sortOrder: z.number().int().nonnegative(),
});

export type GradeBand = z.infer<typeof gradeBandSchema>;

export const gymCreateSchema = z.object({
  id: z
    .string()
    .trim()
    .min(1)
    .regex(/^[a-z0-9][a-z0-9-_]*$/, "gym id must use lowercase slug characters"),
  name: z.string().trim().min(1),
  brand: z.string().trim().min(1).nullable().optional(),
  branchName: z.string().trim().min(1).nullable().optional(),
  latitude: z.number().min(-90).max(90).nullable().optional(),
  longitude: z.number().min(-180).max(180).nullable().optional(),
  geofenceRadiusM: z.number().int().positive().default(250),
  gradeBands: z.array(gradeBandSchema).min(1),
  hardnessOffset: z.number().min(-10).max(10).default(0),
  notes: z.string().nullable().optional(),
});

export const gymUpdateSchema = gymCreateSchema
  .omit({ id: true })
  .partial()
  .refine((data) => Object.keys(data).length > 0, {
    message: "at least one field must be provided for update",
  });

export type GymCreateInput = z.infer<typeof gymCreateSchema>;
export type GymUpdateInput = z.infer<typeof gymUpdateSchema>;

export const syncSessionInputSchema = z.object({
  id: z.string().uuid(),
  gymId: z.string().trim().min(1),
  startedAt: isoTimestampSchema,
  endedAt: isoTimestampSchema.nullable().optional(),
  durationSec: z.number().int().nonnegative().nullable().optional(),
  warmupDurationSec: z.number().int().nonnegative().nullable().optional(),
  avgHr: z.number().nonnegative().nullable().optional(),
  maxHr: z.number().nonnegative().nullable().optional(),
  activeKcal: z.number().nonnegative().nullable().optional(),
  hrZones: z.record(z.string(), z.number().nonnegative()).nullable().optional(),
  srpe: z.number().int().min(1).max(10).nullable().optional(),
  notes: z.string().nullable().optional(),
  source: z.string().trim().min(1).default("watch"),
  syncVersion: z.number().int().positive().default(1),
});

export const syncProblemInputSchema = z.object({
  id: z.string().uuid(),
  gymId: z.string().trim().min(1).optional(),
  gradeCode: z.string().trim().min(1),
  gradeLabel: z.string().trim().min(1),
  nominalV: z.number().nullable().optional(),
  effectiveV: z.number().nullable().optional(),
  wallAngle: z.enum(WALL_ANGLES),
  styles: z
    .array(z.enum(CLIMB_STYLES))
    .max(2)
    .refine((items) => new Set(items).size === items.length, {
      message: "styles must not contain duplicates",
    })
    .default([]),
  techniques: z
    .array(z.enum(CLIMB_TECHNIQUES))
    .max(2)
    .refine((items) => new Set(items).size === items.length, {
      message: "techniques must not contain duplicates",
    })
    .default([]),
  status: z.enum(PROBLEM_STATUSES).default("projecting"),
  firstSeenAt: isoTimestampSchema.optional(),
});

export const syncAttemptInputSchema = z.object({
  id: z.string().uuid(),
  problemId: z.string().uuid(),
  attemptBucket: z.enum(ATTEMPT_BUCKETS),
  result: z.enum(ATTEMPT_RESULTS),
  isContinuation: z.boolean().default(false),
  recordedAt: isoTimestampSchema,
  undoneAt: isoTimestampSchema.nullable().optional(),
  attemptCount: z.number().int().positive().nullable().optional(),
});

export const syncSessionPayloadSchema = z.object({
  session: syncSessionInputSchema,
  problems: z.array(syncProblemInputSchema).default([]),
  attempts: z.array(syncAttemptInputSchema).default([]),
});

export type SyncSessionPayload = z.infer<typeof syncSessionPayloadSchema>;
