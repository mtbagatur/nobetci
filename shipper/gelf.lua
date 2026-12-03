-- Maps a Keycloak JSON log line to GELF 1.1 for Graylog's Kafka GELF input.
-- Keycloak audit events (logger org.keycloak.events) carry key="value" pairs in the message;
-- they become searchable fields (event_type, event_error, event_ipAddress, ...).
local levels = { FATAL = 2, ERROR = 3, WARN = 4, INFO = 6, DEBUG = 7, TRACE = 7 }

function to_gelf(tag, ts, rec)
  local msg = rec["message"] or "(empty)"
  local out = {
    version = "1.1",
    host = rec["hostName"] or "keycloak",
    short_message = msg,
    timestamp = ts,
    level = levels[rec["level"] or "INFO"] or 6,
    _service = "keycloak",
    _log_level = rec["level"],
    _logger = rec["loggerName"],
    _thread = rec["threadName"],
  }
  if rec["stackTrace"] and rec["stackTrace"] ~= "" then
    out["full_message"] = msg .. "\n" .. rec["stackTrace"]
    out["_has_stacktrace"] = "true"
  end
  if rec["loggerName"] == "org.keycloak.events" then
    for k, v in string.gmatch(msg, '([%w_]+)="([^"]*)"') do out["_event_" .. k] = v end
  end
  return 1, ts, out
end
