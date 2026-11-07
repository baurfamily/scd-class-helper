import Foundation

#if os(macOS)
import os
import OpenTelemetryApi
import OpenTelemetrySdk
import OpenTelemetryProtocolExporterCommon
import OpenTelemetryProtocolExporterHttp

/// OpenTelemetry export for macOS, where the New Relic agent isn't available (iOS/visionOS keep the agent).
/// Data goes to New Relic's OTLP endpoint.
///
/// Configured from Info.plist keys (set via Secrets.xcconfig):
/// - `OTelAPIKey`: New Relic ingest license key, sent as the `api-key` header. Telemetry is off when empty.
///   This is a different key from the iOS agent's `NewRelicToken`.
/// - `OTelEndpoint`: OTLP base URL; defaults to `https://otlp.nr-data.net`.
final class Telemetry: @unchecked Sendable {
    static let shared = Telemetry()
    fileprivate static let log = os.Logger(subsystem: Bundle.main.bundleIdentifier ?? "SCDClassHelper", category: "Telemetry")

    private let lock = NSLock()
    private var tracerProvider: TracerProviderSdk?
    private var loggerProvider: LoggerProviderSdk?
    private var logProcessor: BatchLogRecordProcessor?
    private var tracer: Tracer?
    private var logger: OpenTelemetryApi.Logger?

    /// Reads configuration and starts exporting. Safe to call more than once.
    func start() {
        lock.lock()
        defer { lock.unlock() }
        guard tracer == nil else { return }

        let info = Bundle.main.infoDictionary ?? [:]
        guard let key = info["OTelAPIKey"] as? String, !key.isEmpty else {
            Telemetry.log.notice("Disabled: Info.plist has no OTelAPIKey")
            return
        }
        let base = (info["OTelEndpoint"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "https://otlp.nr-data.net"
        guard let baseURL = URL(string: base) else {
            Telemetry.log.error("Disabled: invalid OTelEndpoint \(base, privacy: .public)")
            return
        }
        Telemetry.log.notice("Enabled: exporting to \(base, privacy: .public) (key length \(key.count))")

        let config = OtlpConfiguration(headers: [("api-key", key)])
        let resource = Resource().merging(other: Resource(attributes: [
            "service.name": .string("SCD Class Helper"),
            "service.version": .string(info["CFBundleShortVersionString"] as? String ?? "unknown"),
            "service.instance.id": .string(Bundle.main.bundleIdentifier ?? "unknown"),
            "os.type": .string("darwin"),
            "os.version": .string(ProcessInfo.processInfo.operatingSystemVersionString)
        ]))

        let spanExporter = OtlpHttpTraceExporter(endpoint: baseURL.appendingPathComponent("v1/traces"), config: config, httpClient: LoggingHTTPClient())
        let tracerProvider = TracerProviderBuilder()
            .with(resource: resource)
            .add(spanProcessor: BatchSpanProcessor(spanExporter: spanExporter))
            .build()
        let logExporter = OtlpHttpLogExporter(endpoint: baseURL.appendingPathComponent("v1/logs"), config: config, httpClient: LoggingHTTPClient())
        let logProcessor = BatchLogRecordProcessor(logRecordExporter: logExporter)
        let loggerProvider = LoggerProviderBuilder()
            .with(resource: resource)
            .with(processors: [logProcessor])
            .build()

        self.tracerProvider = tracerProvider
        self.logProcessor = logProcessor
        self.loggerProvider = loggerProvider
        tracer = tracerProvider.get(instrumentationName: "SCDClassHelper")
        logger = loggerProvider.get(instrumentationScopeName: "SCDClassHelper")

        event("app.launch")
    }

    /// Records a named event as an OTLP log record.
    func event(_ name: String, attributes: [String: Any] = [:]) {
        guard let logger else { return }
        logger.logRecordBuilder()
            .setEventName(name)
            .setBody(.string(name))
            .setSeverity(.info)
            .setAttributes(Telemetry.attributeValues(attributes))
            .emit()
    }

    /// Times `operation` as a span, marking it as an error if it throws.
    func span<T>(_ name: String, attributes: [String: Any] = [:], _ operation: () async throws -> T) async rethrows -> T {
        guard let tracer else { return try await operation() }
        let span = tracer.spanBuilder(spanName: name).startSpan()
        for (key, value) in Telemetry.attributeValues(attributes) { span.setAttribute(key: key, value: value) }
        do {
            let result = try await operation()
            span.end()
            return result
        } catch {
            span.status = .error(description: "\(error)")
            span.end()
            throw error
        }
    }

    /// Sends anything still queued; call when the app is about to quit.
    func flush() {
        tracerProvider?.forceFlush()
        logProcessor?.forceFlush()
    }

    private static func attributeValues(_ attributes: [String: Any]) -> [String: AttributeValue] {
        attributes.mapValues { value in
            switch value {
            case let v as Bool: .bool(v)
            case let v as Int: .int(v)
            case let v as Double: .double(v)
            default: .string("\(value)")
            }
        }
    }
}

/// Wraps the SDK's HTTP client to log each export's outcome, so delivery can be checked in Console.app.
private final class LoggingHTTPClient: HTTPClient {
    private let base = BaseHTTPClient()

    func send(request: URLRequest, completion: @escaping (Result<HTTPURLResponse, Error>) -> Void) {
        let url = request.url?.absoluteString ?? "?"
        let bytes = request.httpBody?.count ?? 0
        Telemetry.log.notice("POST \(url, privacy: .public) (\(bytes) bytes)")
        base.send(request: request) { result in
            switch result {
            case .success(let response):
                Telemetry.log.notice("Response \(response.statusCode) from \(url, privacy: .public)")
            case .failure(let error):
                Telemetry.log.error("Export to \(url, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            }
            completion(result)
        }
    }

    func send(request: URLRequest) async throws -> HTTPURLResponse {
        try await base.send(request: request)
    }
}
#endif
