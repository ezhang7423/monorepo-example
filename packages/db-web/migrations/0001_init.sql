CREATE TABLE IF NOT EXISTS web_health_checks (
  id bigserial PRIMARY KEY,
  status text NOT NULL DEFAULT 'ok',
  checked_at timestamptz NOT NULL DEFAULT now()
);
