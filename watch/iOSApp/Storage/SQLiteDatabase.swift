
import Foundation
import SQLite3

struct SQLiteFailure: LocalizedError {
    let code: Int32
    let message: String
    var errorDescription: String? { "SQLite \(code): \(message)" }
}

enum SQLValue {
    case null, integer(Int64), text(String), blob(Data)

    var int: Int64? { if case .integer(let value) = self { return value }; return nil }
    var string: String? { if case .text(let value) = self { return value }; return nil }
    var bytes: Data? { if case .blob(let value) = self { return value }; return nil }

    static func optional(_ value: Int64?) -> Self { value.map(Self.integer) ?? .null }
    static func optional(_ value: String?) -> Self { value.map(Self.text) ?? .null }
    static func optional(_ value: Data?) -> Self { value.map(Self.blob) ?? .null }
}

struct SQLRow {
    let fields: [String: SQLValue]
    subscript(_ key: String) -> SQLValue { fields[key] ?? .null }

    func text(_ key: String) throws -> String {
        guard let value = self[key].string else { throw PhoneStoreError.recovery("Missing SQLite text: \(key)") }
        return value
    }

    func int(_ key: String) throws -> Int64 {
        guard let value = self[key].int else { throw PhoneStoreError.recovery("Missing SQLite integer: \(key)") }
        return value
    }

    func decode<T: Decodable>(_ type: T.Type, _ key: String) throws -> T {
        guard let bytes = self[key].bytes else { throw PhoneStoreError.recovery("Missing SQLite blob: \(key)") }
        return try PayloadCodec.decode(type, from: bytes)
    }
}

/// The owning PhoneStore uses this connection synchronously on its actor.
final class SQLiteDatabase {
    private var handle: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(url: URL, create: Bool = true) throws {
        if create {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX | (create ? SQLITE_OPEN_CREATE : 0)
        let status = sqlite3_open_v2(url.path, &handle, flags, nil)
        guard status == SQLITE_OK else {
            let failure = error(status)
            close()
            throw failure
        }
        do {
            try executeScript("""
                PRAGMA busy_timeout = 3000;
                PRAGMA foreign_keys = ON;
                PRAGMA journal_mode = WAL;
                PRAGMA synchronous = FULL;
                """)
            guard try query("PRAGMA journal_mode").first?["journal_mode"].string == "wal",
                  try query("PRAGMA foreign_keys").first?["foreign_keys"].int == 1 else {
                throw PhoneStoreError.recovery("SQLite WAL or foreign keys unavailable")
            }
        } catch {
            close()
            throw error
        }
    }

    deinit { close() }

    func close() {
        if let handle {
            sqlite3_close_v2(handle)
            self.handle = nil
        }
    }

    func executeScript(_ sql: String) throws {
        guard let handle else { throw error(SQLITE_MISUSE) }
        let status = sqlite3_exec(handle, sql, nil, nil, nil)
        guard status == SQLITE_OK else { throw error(status) }
    }

    @discardableResult
    func execute(_ sql: String, _ values: [SQLValue] = []) throws -> Int {
        try withStatement(sql, values) { statement in
            let status = sqlite3_step(statement)
            guard status == SQLITE_DONE else { throw error(status) }
            return Int(sqlite3_changes(handle))
        }
    }

    func query(_ sql: String, _ values: [SQLValue] = []) throws -> [SQLRow] {
        try withStatement(sql, values) { statement in
            var rows: [SQLRow] = []
            while true {
                let status = sqlite3_step(statement)
                if status == SQLITE_DONE { return rows }
                guard status == SQLITE_ROW else { throw error(status) }
                var fields: [String: SQLValue] = [:]
                for index in 0..<sqlite3_column_count(statement) {
                    let name = String(cString: sqlite3_column_name(statement, index))
                    switch sqlite3_column_type(statement, index) {
                    case SQLITE_INTEGER: fields[name] = .integer(sqlite3_column_int64(statement, index))
                    case SQLITE_TEXT:
                        if let pointer = sqlite3_column_text(statement, index) {
                            let utf8 = UnsafeBufferPointer(start: pointer, count: Int(sqlite3_column_bytes(statement, index)))
                            fields[name] = .text(String(decoding: utf8, as: UTF8.self))
                        }
                    case SQLITE_BLOB:
                        if let pointer = sqlite3_column_blob(statement, index) {
                            fields[name] = .blob(Data(bytes: pointer, count: Int(sqlite3_column_bytes(statement, index))))
                        } else {
                            fields[name] = .blob(Data())
                        }
                    default: fields[name] = .null
                    }
                }
                rows.append(SQLRow(fields: fields))
            }
        }
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            _ = try? execute("ROLLBACK")
            throw error
        }
    }

    func verifyIntegrity() throws {
        guard try query("PRAGMA integrity_check").map({ $0["integrity_check"].string }) == ["ok"],
              try query("PRAGMA foreign_key_check").isEmpty else {
            throw PhoneStoreError.recovery("SQLite integrity or foreign key check failed")
        }
    }

    func checkpoint() throws {
        guard try query("PRAGMA wal_checkpoint(TRUNCATE)").first?["busy"].int == 0 else {
            throw PhoneStoreError.recovery("SQLite WAL checkpoint is busy")
        }
    }

    private func withStatement<T>(_ sql: String, _ values: [SQLValue], _ body: (OpaquePointer) throws -> T) throws -> T {
        guard let handle else { throw error(SQLITE_MISUSE) }
        var prepared: OpaquePointer?
        let status = sqlite3_prepare_v2(handle, sql, -1, &prepared, nil)
        defer { sqlite3_finalize(prepared) }
        guard status == SQLITE_OK, let statement = prepared else { throw error(status) }
        guard Int(sqlite3_bind_parameter_count(statement)) == values.count else { throw error(SQLITE_RANGE) }
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let result: Int32
            switch value {
            case .null: result = sqlite3_bind_null(statement, index)
            case .integer(let value): result = sqlite3_bind_int64(statement, index, value)
            case .text(let value):
                guard let count = Int32(exactly: value.utf8.count) else { throw error(SQLITE_TOOBIG) }
                result = value.withCString { sqlite3_bind_text(statement, index, $0, count, transient) }
            case .blob(let value):
                if value.isEmpty {
                    result = sqlite3_bind_zeroblob(statement, index, 0)
                } else {
                    result = value.withUnsafeBytes {
                        sqlite3_bind_blob64(statement, index, $0.baseAddress, UInt64($0.count), transient)
                    }
                }
            }
            guard result == SQLITE_OK else { throw error(result) }
        }
        return try body(statement)
    }

    private func error(_ code: Int32) -> SQLiteFailure {
        SQLiteFailure(code: code, message: handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Connection closed")
    }
}
