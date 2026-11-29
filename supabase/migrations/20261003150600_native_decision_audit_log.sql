-- Native decision audit trail
CREATE TABLE IF NOT EXISTS decision_audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
  actor_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  source TEXT NOT NULL DEFAULT 'avenize-native',
  policy_version TEXT NOT NULL,
  request_kind TEXT NOT NULL DEFAULT 'general',
  question_hash TEXT,
  decision TEXT NOT NULL CHECK (decision IN ('ALLOW','REVIEW','BLOCK','RECOMMEND')),
  confidence NUMERIC(4,3) NOT NULL CHECK (confidence >= 0 AND confidence <= 1),
  requires_human BOOLEAN NOT NULL DEFAULT FALSE,
  reason TEXT NOT NULL,
  evidence JSONB NOT NULL DEFAULT '[]'::JSONB,
  outcome TEXT,
  human_reviewed BOOLEAN NOT NULL DEFAULT FALSE,
  human_override TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE decision_audit_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS decision_audit_log_viewable ON decision_audit_log;
CREATE POLICY decision_audit_log_viewable ON decision_audit_log
  FOR SELECT TO authenticated
  USING (business_id IN (
    SELECT s.business_id FROM staff s
    WHERE s.user_id = auth.uid() AND s.is_active = TRUE
  ));

DROP POLICY IF EXISTS decision_audit_log_insertable ON decision_audit_log;
CREATE POLICY decision_audit_log_insertable ON decision_audit_log
  FOR INSERT TO authenticated
  WITH CHECK (
    business_id IN (
      SELECT s.business_id FROM staff s
      WHERE s.user_id = auth.uid() AND s.is_active = TRUE
    )
    AND (actor_user_id IS NULL OR actor_user_id = auth.uid())
  );

DROP POLICY IF EXISTS decision_audit_log_updatable ON decision_audit_log;
CREATE POLICY decision_audit_log_updatable ON decision_audit_log
  FOR UPDATE TO authenticated
  USING (business_id IN (
    SELECT s.business_id FROM staff s
    WHERE s.user_id = auth.uid() AND s.is_active = TRUE
  ))
  WITH CHECK (business_id IN (
    SELECT s.business_id FROM staff s
    WHERE s.user_id = auth.uid() AND s.is_active = TRUE
  ));

CREATE INDEX IF NOT EXISTS idx_decision_audit_business_created
  ON decision_audit_log(business_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_decision_audit_decision
  ON decision_audit_log(business_id, decision, created_at DESC);

COMMENT ON TABLE decision_audit_log IS 'Auditable record of Avenize native decision-engine evaluations; external decision providers are optional and not required.';
