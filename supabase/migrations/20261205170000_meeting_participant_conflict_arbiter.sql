-- Compatibility arbiter for meeting participant staff upserts.
--
-- The canonical partial unique index (meeting_id, staff_id) WHERE staff_id IS
-- NOT NULL is correct for join_meeting's explicit conflict predicate. A legacy
-- invitation RPC also performs ON CONFLICT (meeting_id, staff_id) without that
-- predicate, which PostgreSQL cannot infer from a partial index. This full
-- unique index provides the same uniqueness for non-null staff IDs while
-- retaining PostgreSQL's default NULLS DISTINCT behaviour for guest rows.
CREATE UNIQUE INDEX IF NOT EXISTS meeting_participants_meeting_staff_conflict_key
  ON public.meeting_participants (meeting_id, staff_id);
