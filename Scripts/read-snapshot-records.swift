import Foundation

guard CommandLine.arguments.count == 4 else {
    fputs("Usage: read-snapshot-records.swift input.json output.tsv token.txt\n", stderr)
    exit(2)
}

let inputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outputURL = URL(fileURLWithPath: CommandLine.arguments[2])
let tokenURL = URL(fileURLWithPath: CommandLine.arguments[3])

func fail(_ message: String) -> Never {
    fputs("Error: \(message)\n", stderr)
    exit(1)
}

do {
    let data = try Data(contentsOf: inputURL)
    guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        fail("CloudKit response is not a JSON object")
    }
    guard let records = root["records"] as? [[String: Any]] else {
        fail("CloudKit response does not contain a records array")
    }
    let output = try FileHandle(forWritingTo: outputURL)
    defer { try? output.close() }
    try output.seekToEnd()

    for record in records {
        let recordID = record["recordID"] as? [String: Any]
        guard let recordName = record["recordName"] as? String
                ?? recordID?["recordName"] as? String else {
            fail("CloudKit record is missing its record name")
        }
        let fields = record["fields"] as? [String: Any] ?? [:]
        let versionField = fields["version"] as? [String: Any]
        let countField = fields["danceCount"] as? [String: Any]
        let fileField = fields["file"] as? [String: Any]
        let version = versionField?["value"] as? String ?? ""
        let count: String
        if let value = countField?["value"] as? NSNumber {
            count = value.stringValue
        } else if let value = countField?["value"] as? String {
            count = value
        } else {
            count = ""
        }
        let hasFile = fileField?["value"] == nil ? "0" : "1"
        let row = "\(recordName)\t\(version)\t\(count)\t\(hasFile)\n"
        try output.write(contentsOf: Data(row.utf8))
    }

    if let token = root["continuationToken"] as? String, !token.isEmpty {
        try Data(token.utf8).write(to: tokenURL)
    } else {
        try Data().write(to: tokenURL)
    }
} catch {
    fail(error.localizedDescription)
}
