-- Reset an old approval when a completed task is reopened. A task that is
-- completed again must pass review again; otherwise stale approval metadata
-- would incorrectly carry forward to materially changed work.
CREATE OR REPLACE FUNCTION public.reset_project_task_review_on_reopen()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF OLD.status = 'done'
     AND NEW.status IS DISTINCT FROM 'done'
     -- A review RPC may intentionally move the task to in_progress while
     -- recording needs_rework. Do not erase that new decision.
     AND NEW.review_status IS NOT DISTINCT FROM OLD.review_status
     AND NEW.review_comment IS NOT DISTINCT FROM OLD.review_comment
     AND NEW.reviewed_by IS NOT DISTINCT FROM OLD.reviewed_by
     AND NEW.reviewed_at IS NOT DISTINCT FROM OLD.reviewed_at THEN
    NEW.review_status := 'pending';
    NEW.review_comment := NULL;
    NEW.reviewed_by := NULL;
    NEW.reviewed_at := NULL;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.reset_project_task_review_on_reopen() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_reset_project_task_review_on_reopen ON public.tasks;
CREATE TRIGGER trg_reset_project_task_review_on_reopen
BEFORE UPDATE OF status ON public.tasks
FOR EACH ROW
EXECUTE FUNCTION public.reset_project_task_review_on_reopen();
