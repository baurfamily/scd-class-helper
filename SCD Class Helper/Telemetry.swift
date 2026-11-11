import Foundation
import SwiftUI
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
nonisolated final class Telemetry: @unchecked Sendable {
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
            "service.build": .string(info["CFBundleVersion"] as? String ?? "unknown"),
            "session.id": .string(UUID().uuidString),
            "os.type": .string("darwin"),
            "os.name": .string("macOS"),
            "os.version": .string(ProcessInfo.processInfo.operatingSystemVersionString),
            "device.model.identifier": .string(Telemetry.modelIdentifier),
            "device.manufacturer": .string("Apple"),
            "app.locale": .string(Locale.current.identifier)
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

    /// Records a caught error as an error-level log. Only the error's type, domain and code are sent,
    /// since messages can contain file paths or other personal details.
    func error(_ name: String, _ error: Error, attributes: [String: Any] = [:]) {
        guard let logger else { return }
        var all = attributes
        all["error.type"] = Telemetry.describe(error)
        let ns = error as NSError
        all["error.domain"] = ns.domain
        all["error.code"] = ns.code
        logger.logRecordBuilder()
            .setEventName(name)
            .setBody(.string(name))
            .setSeverity(.error)
            .setAttributes(Telemetry.attributeValues(all))
            .emit()
    }

    /// Times a network request as a client span. Only the host and path are recorded, never the query.
    func http<T>(_ url: URL, _ operation: () async throws -> (T, URLResponse)) async throws -> (T, URLResponse) {
        guard let tracer else { return try await operation() }
        let span = tracer.spanBuilder(spanName: "HTTP GET")
            .setSpanKind(spanKind: .client)
            .startSpan()
        span.setAttribute(key: "http.request.method", value: .string("GET"))
        span.setAttribute(key: "server.address", value: .string(url.host() ?? "unknown"))
        span.setAttribute(key: "url.path", value: .string(url.path()))
        do {
            let result = try await operation()
            if let response = result.1 as? HTTPURLResponse {
                span.setAttribute(key: "http.response.status_code", value: .int(response.statusCode))
                if response.statusCode >= 400 { span.status = .error(description: "HTTP \(response.statusCode)") }
            }
            span.end()
            return result
        } catch {
            span.status = .error(description: Telemetry.describe(error))
            span.end()
            throw error
        }
    }

    /// Sends anything still queued; call when the app is about to quit.
    func flush() {
        tracerProvider?.forceFlush()
        logProcessor?.forceFlush()
    }

    private static func describe(_ error: Error) -> String {
        String(reflecting: type(of: error))
    }

    /// The Mac's hardware identifier, e.g. "Mac14,2".
    private static let modelIdentifier: String = {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "unknown" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }()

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
#else
#if os(iOS) || os(visionOS)
import NewRelic
import os

/// Mirrors the macOS API on top of the New Relic agent, so events share names across platforms.
/// Network requests are traced automatically by the agent, so `http` and `span` just run the operation.
nonisolated final class Telemetry: Sendable {
    static let shared = Telemetry()
    private static let eventType = "SCDClassHelper"
    private let isRunning = OSAllocatedUnfairLock(initialState: false)

    /// Call once the New Relic agent has been started (after consent).
    func start() {
        isRunning.withLock { $0 = true }
        event("app.launch")
    }

    func event(_ name: String, attributes: [String: Any] = [:]) {
        guard isRunning.withLock({ $0 }) else { return }
        NewRelic.recordCustomEvent(Telemetry.eventType, name: name, attributes: attributes)
    }

    /// Only the error's type, domain and code are sent, as on macOS.
    func error(_ name: String, _ error: Error, attributes: [String: Any] = [:]) {
        guard isRunning.withLock({ $0 }) else { return }
        var all = attributes
        all["error.type"] = String(reflecting: type(of: error))
        let ns = error as NSError
        all["error.domain"] = ns.domain
        all["error.code"] = ns.code
        all["severity"] = "error"
        NewRelic.recordCustomEvent(Telemetry.eventType, name: name, attributes: all)
    }

    func span<T>(_ name: String, attributes: [String: Any] = [:], _ operation: () async throws -> T) async rethrows -> T {
        try await operation()
    }
    func http<T>(_ url: URL, _ operation: () async throws -> (T, URLResponse)) async throws -> (T, URLResponse) {
        try await operation()
    }
    func flush() {}
}
#else
/// No-op stand-in for platforms without telemetry.
nonisolated final class Telemetry: Sendable {
    static let shared = Telemetry()
    func start() {}
    func event(_ name: String, attributes: [String: Any] = [:]) {}
    func error(_ name: String, _ error: Error, attributes: [String: Any] = [:]) {}
    func span<T>(_ name: String, attributes: [String: Any] = [:], _ operation: () async throws -> T) async rethrows -> T {
        try await operation()
    }
    func http<T>(_ url: URL, _ operation: () async throws -> (T, URLResponse)) async throws -> (T, URLResponse) {
        try await operation()
    }
    func flush() {}
}
#endif
#endif

extension SwiftUI.View {
    /// Records a `screen.view` event each time this view appears (macOS only).
    func trackScreen(_ name: String) -> some SwiftUI.View {
        onAppear { Telemetry.shared.event("screen.view", attributes: ["screen.name": name]) }
    }
}
