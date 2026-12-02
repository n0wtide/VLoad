CREATE TABLE IF NOT EXISTS gyms (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  brand TEXT,
  branch_name TEXT,
  latitude REAL,
  longitude REAL,
  geofence_radius_m INTEGER NOT NULL DEFAULT 250 CHECK (geofence_radius_m > 0),
  grade_bands_json TEXT NOT NULL,
  hardness_offset REAL NOT NULL DEFAULT 0.0,
  notes TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sessions (
  id TEXT PRIMARY KEY,
  gym_id TEXT NOT NULL REFERENCES gyms(id),
  started_at TEXT NOT NULL,
  ended_at TEXT,
  duration_sec INTEGER CHECK (duration_sec IS NULL OR duration_sec >= 0),
  warmup_duration_sec INTEGER CHECK (warmup_duration_sec IS NULL OR warmup_duration_sec >= 0),
  avg_hr REAL CHECK (avg_hr IS NULL OR avg_hr >= 0),
  max_hr REAL CHECK (max_hr IS NULL OR max_hr >= 0),
  active_kcal REAL CHECK (active_kcal IS NULL OR active_kcal >= 0),
  hr_zones_json TEXT,
  srpe INTEGER CHECK (srpe IS NULL OR (srpe >= 1 AND srpe <= 10)),
  notes TEXT,
  source TEXT NOT NULL DEFAULT 'watch',
  sync_version INTEGER NOT NULL DEFAULT 1 CHECK (sync_version >= 1),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS boulder_problems (
  id TEXT PRIMARY KEY,
  gym_id TEXT NOT NULL REFERENCES gyms(id),
  grade_code TEXT NOT NULL,
  grade_label TEXT NOT NULL,
  nominal_v REAL,
  effective_v REAL,
  wall_angle TEXT NOT NULL CHECK (wall_angle IN ('slab', 'vertical', 'slight_overhang', 'steep_overhang', 'roof')),
  styles_json TEXT NOT NULL DEFAULT '[]',
  techniques_json TEXT NOT NULL DEFAULT '[]',
  status TEXT NOT NULL DEFAULT 'projecting' CHECK (status IN ('sent', 'projecting', 'archived')),
  first_seen_at TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS climb_attempts (
  id TEXT PRIMARY KEY,
  session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  problem_id TEXT NOT NULL REFERENCES boulder_problems(id),
  attempt_bucket TEXT NOT NULL CHECK (attempt_bucket IN ('flash', '2', '3', '4', '5', '6', '7', 'gt7', 'project')),
  result TEXT NOT NULL CHECK (result IN ('sent', 'unfinished')),
  is_continuation INTEGER NOT NULL DEFAULT 0 CHECK (is_continuation IN (0, 1)),
  recorded_at TEXT NOT NULL,
  undone_at TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_sessions_started_at ON sessions(started_at DESC);
CREATE INDEX IF NOT EXISTS idx_sessions_gym_id ON sessions(gym_id);
CREATE INDEX IF NOT EXISTS idx_problems_gym_status ON boulder_problems(gym_id, status);
CREATE INDEX IF NOT EXISTS idx_attempts_session_id ON climb_attempts(session_id);
CREATE INDEX IF NOT EXISTS idx_attempts_problem_id ON climb_attempts(problem_id);
