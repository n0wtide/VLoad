
import Foundation

enum SQLiteMigrations {
    static let version = 2

    static func apply(to database: SQLiteDatabase) throws {
        let current = try database.query("PRAGMA user_version").first?["user_version"].int ?? -1
        switch current {
        case 0, 1:
            try database.transaction {
                if current == 0 { try database.executeScript(initialSchema) }
                try database.executeScript(recapSchema)
                try database.execute("PRAGMA user_version = 2")
            }
        case Int64(version): break
        default: throw PhoneStoreError.recovery("Unsupported SQLite schema version")
        }
    }

    private static let recapSchema = """
        CREATE TABLE recaps (id TEXT PRIMARY KEY, record BLOB NOT NULL);
        CREATE TABLE recap_messages (
            recap_id TEXT REFERENCES recaps(id) ON DELETE CASCADE, ordinal INTEGER, record BLOB NOT NULL,
            PRIMARY KEY(recap_id, ordinal)
        );
        CREATE TABLE recap_observations (
            recap_id TEXT REFERENCES recaps(id) ON DELETE CASCADE, ordinal INTEGER, record BLOB NOT NULL,
            PRIMARY KEY(recap_id, ordinal)
        );
        CREATE TABLE recap_categories (id TEXT PRIMARY KEY, record BLOB NOT NULL);
        CREATE TABLE test_sessions (id TEXT PRIMARY KEY COLLATE NOCASE REFERENCES sessions(id));
        CREATE TABLE recap_preparation (
            session_id TEXT PRIMARY KEY COLLATE NOCASE REFERENCES sessions(id), state TEXT NOT NULL,
            checklist BLOB, model TEXT
        );
        """

    static let initialSchema = """
        CREATE TABLE gyms (
            id TEXT PRIMARY KEY, record_json BLOB NOT NULL, origin TEXT NOT NULL,
            local_revision INTEGER NOT NULL, modified_ms INTEGER NOT NULL, is_archived INTEGER NOT NULL
        );
        CREATE TABLE sessions (
            id TEXT PRIMARY KEY COLLATE NOCASE, gym_id TEXT NOT NULL REFERENCES gyms(id),
            started_ms INTEGER NOT NULL, ended_ms INTEGER, duration_sec INTEGER, srpe INTEGER,
            has_notes INTEGER NOT NULL, payload_json BLOB NOT NULL, original_watch_json BLOB,
            gym_snapshot_json BLOB NOT NULL, sync_version INTEGER NOT NULL, local_revision INTEGER NOT NULL,
            watch_version INTEGER, payload_digest TEXT NOT NULL, watch_digest TEXT,
            created_ms INTEGER NOT NULL, modified_ms INTEGER NOT NULL, origin TEXT NOT NULL
        );
        CREATE INDEX idx_sessions_time ON sessions(started_ms DESC, id DESC);
        CREATE INDEX idx_sessions_gym_time ON sessions(gym_id, started_ms DESC, id DESC);
        CREATE INDEX idx_sessions_missing_srpe ON sessions(started_ms DESC, id DESC) WHERE srpe IS NULL;
        CREATE TABLE session_summaries (
            session_id TEXT PRIMARY KEY COLLATE NOCASE REFERENCES sessions(id) ON DELETE CASCADE,
            source_revision INTEGER NOT NULL, analytics_version INTEGER NOT NULL, summary_json BLOB NOT NULL,
            gym_name TEXT NOT NULL
        );
        CREATE TABLE problem_refs (
            session_id TEXT COLLATE NOCASE REFERENCES sessions(id) ON DELETE CASCADE,
            problem_id TEXT COLLATE NOCASE NOT NULL, gym_id TEXT NOT NULL REFERENCES gyms(id),
            first_seen_ms INTEGER, last_active_ms INTEGER, PRIMARY KEY(session_id, problem_id)
        );
        CREATE INDEX idx_problem_history ON problem_refs(problem_id, last_active_ms DESC);
        CREATE TABLE attempt_refs (
            attempt_id TEXT PRIMARY KEY COLLATE NOCASE,
            session_id TEXT COLLATE NOCASE NOT NULL, problem_id TEXT COLLATE NOCASE NOT NULL,
            recorded_ms INTEGER NOT NULL, ordinal INTEGER NOT NULL, is_undone INTEGER NOT NULL,
            FOREIGN KEY(session_id, problem_id) REFERENCES problem_refs(session_id, problem_id) ON DELETE CASCADE
        );
        CREATE INDEX idx_attempt_session ON attempt_refs(session_id, ordinal);
        CREATE TABLE problem_archives (
            problem_id TEXT PRIMARY KEY COLLATE NOCASE, gym_id TEXT REFERENCES gyms(id),
            archived_ms INTEGER NOT NULL, local_revision INTEGER NOT NULL, reason TEXT
        );
        CREATE TABLE relay_seeds (
            problem_id TEXT PRIMARY KEY COLLATE NOCASE, line_json BLOB NOT NULL, through_ms INTEGER NOT NULL,
            prior_attempts INTEGER NOT NULL, origin TEXT NOT NULL
        );
        CREATE TABLE backup_jobs (
            kind TEXT NOT NULL, entity_id TEXT NOT NULL COLLATE NOCASE, target_id TEXT NOT NULL,
            wanted_revision INTEGER NOT NULL, wanted_version INTEGER NOT NULL, wanted_digest TEXT NOT NULL,
            acked_revision INTEGER, acked_digest TEXT, state TEXT NOT NULL, retry_count INTEGER NOT NULL DEFAULT 0,
            next_retry_ms INTEGER, last_error TEXT, last_success_ms INTEGER, lease_id TEXT,
            sort_ms INTEGER NOT NULL, body BLOB NOT NULL, gym_json BLOB,
            PRIMARY KEY(kind, entity_id, target_id)
        );
        CREATE TABLE watch_receipts (
            sequence INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, entity_id TEXT NOT NULL COLLATE NOCASE,
            UNIQUE(kind, entity_id)
        );
        CREATE TABLE migration_log (
            path TEXT PRIMARY KEY, fingerprint TEXT, result TEXT NOT NULL, detail TEXT, metadata BLOB
        );
        CREATE TABLE conflicts (
            kind TEXT NOT NULL, entity_id TEXT NOT NULL, reason TEXT NOT NULL,
            fingerprint TEXT NOT NULL, incoming BLOB NOT NULL, PRIMARY KEY(kind, entity_id, fingerprint)
        );
        CREATE TABLE store_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        INSERT INTO store_meta VALUES ('revision', '0');
        """
}
