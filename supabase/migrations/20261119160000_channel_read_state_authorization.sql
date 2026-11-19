-- Restrict read-state writes to channels the current staff member can access.
-- channel_reads is used by get_my_channels() to calculate unread counts.
DROP POLICY IF EXISTS "Channel reads own" ON public.channel_reads;
DROP POLICY IF EXISTS channel_reads_manage_own ON public.channel_reads;

CREATE POLICY channel_reads_manage_own
  ON public.channel_reads
  FOR ALL
  TO authenticated
  USING (
    staff_id IN (SELECT id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
  )
  WITH CHECK (
    staff_id IN (SELECT id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
  );
