import Foundation

struct HTTPResp {
    var status: Int = 0
    var data: Data = Data()
    var error: String?
    /// The request ended because no answer came within `timeout` (the connection was made or the
    /// peer was silent), as opposed to an answer with a status or a refused connection.
    var timedOut = false
}

func httpRequest(_ urlString: String,
                 method: String = "GET",
                 headers: [String: String] = [:],
                 body: Data? = nil,
                 timeout: TimeInterval = 5) -> HTTPResp {
    guard let url = URL(string: urlString) else {
        return HTTPResp(error: "bad url: \(urlString)")
    }
    var req = URLRequest(url: url)
    req.httpMethod = method
    req.timeoutInterval = timeout
    for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
    req.httpBody = body

    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = timeout
    config.timeoutIntervalForResource = timeout + 2
    config.waitsForConnectivity = false
    let session = URLSession(configuration: config)

    let sem = DispatchSemaphore(value: 0)
    var resp = HTTPResp()
    let task = session.dataTask(with: req) { data, response, error in
        if let e = error {
            resp.error = e.localizedDescription
            resp.timedOut = (e as? URLError)?.code == .timedOut
        } else if let http = response as? HTTPURLResponse {
            resp.status = http.statusCode
            resp.data = data ?? Data()
        }
        sem.signal()
    }
    task.resume()
    if sem.wait(timeout: .now() + timeout + 2) == .timedOut {
        task.cancel()
        resp.error = "timeout"
        resp.timedOut = true
    }
    session.finishTasksAndInvalidate()
    return resp
}

/// Parse a /v1/models payload into ModelInfo list.
func parseModels(_ data: Data) -> [ModelInfo] {
    guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let arr = obj["data"] as? [[String: Any]] else { return [] }
    var out: [ModelInfo] = []
    for m in arr {
        guard let id = m["id"] as? String else { continue }
        var info = ModelInfo(id: id)
        info.aliases = (m["aliases"] as? [String]) ?? []
        if let meta = m["meta"] as? [String: Any], let ctx = meta["n_ctx"] as? Int {
            info.ctx = ctx
        } else if let ctx = m["max_input_tokens"] as? Int {
            info.ctx = ctx
        }
        out.append(info)
    }
    return out
}

/// GET /v1/models. Tries auth styles: x-api-key + anthropic-version, bearer + anthropic-version, none.
/// A style that answers with a status other than 200 (401, 403) moves on to the next. An attempt that
/// times out ends the loop: a server that sent nothing for `timeout` seconds to one header will send
/// nothing to the next, and each attempt would cost the full `timeout` (15 s for three).
func fetchModels(base: String, token: String?) -> (ok: Bool, models: [ModelInfo], status: Int, error: String?) {
    let url = base.hasSuffix("/") ? String(base.dropLast()) + "/v1/models" : base + "/v1/models"
    var attempts: [[String: String]] = []
    if let t = token, !t.isEmpty {
        attempts.append(["x-api-key": t, "anthropic-version": "2023-06-01"])
        attempts.append(["Authorization": "Bearer \(t)", "anthropic-version": "2023-06-01"])
    }
    attempts.append([:])
    var last = HTTPResp()
    for h in attempts {
        let r = httpRequest(url, headers: h)
        last = r
        if r.status == 200 {
            return (true, parseModels(r.data), 200, nil)
        }
        if r.timedOut { break }
    }
    return (false, [], last.status, last.error ?? "http \(last.status)")
}

/// Minimal POST /v1/messages round-trip used by "check status".
func probeMessages(base: String, token: String?, model: String?, timeout: TimeInterval = 25) -> (ok: Bool, status: Int, error: String?) {
    let url = (base.hasSuffix("/") ? String(base.dropLast()) : base) + "/v1/messages"
    let body: [String: Any] = [
        "model": model ?? "default",
        "max_tokens": 4,
        "messages": [["role": "user", "content": "ping"]]
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: body) else {
        return (false, 0, "encode error")
    }
    var headers = ["content-type": "application/json", "anthropic-version": "2023-06-01"]
    if let t = token, !t.isEmpty { headers["x-api-key"] = t }
    let r = httpRequest(url, method: "POST", headers: headers, body: data, timeout: timeout)
    if r.status == 200 { return (true, 200, nil) }
    let msg = String(data: r.data.prefix(300), encoding: .utf8) ?? ""
    return (false, r.status, (r.error ?? "http \(r.status)") + (msg.isEmpty ? "" : ": \(msg)"))
}

/// GET /api/v0/models on LM Studio (answers without a loaded model). The window of a model
/// is `loaded_context_length` when the model is loaded, else `max_context_length`: the loaded
/// value is the one the server enforces. /v1/models of LM Studio carries neither field.
func fetchLMStudioWindows(base: String, token: String?, timeout: TimeInterval = 3) -> [String: Int] {
    var headers: [String: String] = [:]
    if let t = token, !t.isEmpty { headers["Authorization"] = "Bearer \(t)" }
    let r = httpRequest(base + "/api/v0/models", headers: headers, timeout: timeout)
    guard r.status == 200,
          let obj = try? JSONSerialization.jsonObject(with: r.data) as? [String: Any],
          let arr = obj["data"] as? [[String: Any]] else { return [:] }
    var out: [String: Int] = [:]
    for m in arr {
        guard let id = m["id"] as? String,
              let ctx = (m["loaded_context_length"] as? Int) ?? (m["max_context_length"] as? Int) else { continue }
        out[id] = ctx
    }
    return out
}

/// GET /v1/models/status on oMLX. Only chat models are kept: `model_type` llm or vlm,
/// `is_hidden` false. `ctx` is the configured `max_context_window`, which /v1/models does
/// not report; that list also carries the `claude-*` aliases and non-chat entries.
func fetchOMLXModelStatus(base: String, token: String,
                          timeout: TimeInterval = 3) -> (status: Int, models: [ModelInfo], error: String?) {
    let r = httpRequest(base + "/v1/models/status",
                        headers: ["Authorization": "Bearer \(token)"], timeout: timeout)
    guard r.status == 200 else { return (r.status, [], r.error ?? "http \(r.status)") }
    guard let obj = try? JSONSerialization.jsonObject(with: r.data) as? [String: Any],
          let arr = obj["models"] as? [[String: Any]] else {
        return (r.status, [], "/v1/models/status: no models array")
    }
    let chatTypes: Set<String> = ["llm", "vlm"]
    let models = arr.compactMap { m -> ModelInfo? in
        guard let id = m["id"] as? String,
              let type = m["model_type"] as? String, chatTypes.contains(type),
              (m["is_hidden"] as? Bool) != true else { return nil }
        return ModelInfo(id: id, ctx: m["max_context_window"] as? Int,
                         loaded: m["loaded"] as? Bool,
                         maxOutputTokens: m["max_tokens"] as? Int,
                         diskBytes: (m["estimated_size"] as? NSNumber)?.int64Value,
                         residentBytes: (m["actual_size"] as? NSNumber)?.int64Value)
    }
    return (200, models, nil)
}

/// Values of oMLX's GET /api/status (needs the key). Every field is optional: oMLX may rename
/// one between versions, and a missing value is reported as null (docs/04 4.7).
struct OMLXServerStatus {
    var version: String?
    var defaultModel: String?
    var activeRequests: Int?
    var waitingRequests: Int?
    var avgPrefillTps: Double?
    var avgGenerationTps: Double?
    /// `model_memory_max`: oMLX's memory ceiling (`final_ceiling` of /health).
    var modelMemoryMaxBytes: Int64?
    /// `model_memory_used`: memory the loaded models take.
    var modelMemoryUsedBytes: Int64?
}

func fetchOMLXServerStatus(base: String, token: String, timeout: TimeInterval = 3) -> OMLXServerStatus? {
    let r = httpRequest(base + "/api/status", headers: ["Authorization": "Bearer \(token)"], timeout: timeout)
    guard r.status == 200,
          let obj = try? JSONSerialization.jsonObject(with: r.data) as? [String: Any] else { return nil }
    return OMLXServerStatus(
        version: obj["version"] as? String,
        defaultModel: obj["default_model"] as? String,
        activeRequests: obj["active_requests"] as? Int,
        waitingRequests: obj["waiting_requests"] as? Int,
        avgPrefillTps: (obj["avg_prefill_tps"] as? NSNumber)?.doubleValue,
        avgGenerationTps: (obj["avg_generation_tps"] as? NSNumber)?.doubleValue,
        modelMemoryMaxBytes: (obj["model_memory_max"] as? NSNumber)?.int64Value,
        modelMemoryUsedBytes: (obj["model_memory_used"] as? NSNumber)?.int64Value)
}

/// Whether a POST route exists, read from the status of a request with an empty JSON body
/// (docs/04 4.5.2). The body fails validation, so no model is loaded and nothing is generated.
/// 400 or 422: the route exists. 404 or 405: it does not. Anything else: not known (nil).
func probeRoute(_ url: String, headers: [String: String], timeout: TimeInterval = 3) -> Bool? {
    var h = headers
    h["content-type"] = "application/json"
    let r = httpRequest(url, method: "POST", headers: h, body: Data("{}".utf8), timeout: timeout)
    switch r.status {
    case 400, 422: return true
    case 404, 405: return false
    default: return nil
    }
}
