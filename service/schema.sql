CREATE TABLE IF NOT EXISTS urlq_queue (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  url TEXT NOT NULL,
  normalized_url TEXT NOT NULL,
  title TEXT,
  source TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('queued','processing','done','failed')),
  attempts INTEGER NOT NULL DEFAULT 0,
  last_error TEXT,
  next_attempt_at TEXT
);

CREATE UNIQUE INDEX IF NOT EXISTS urlq_queue_normalized_url
  ON urlq_queue(normalized_url);

CREATE INDEX IF NOT EXISTS urlq_queue_status_next_attempt
  ON urlq_queue(status, next_attempt_at, created_at);
