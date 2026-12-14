import Foundation

struct HTTPResp {
    var status: Int = 0
    var data: Data = Data()
    var error: String?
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
        return ModelInfo(id: id, ctx: m["max_context_window"] as? Int)
    }
    return (200, models, nil)
}
