-- Channel-wide pins for important Avenize Connect messages.
-- Pin visibility follows channel membership. Pins never widen message access.
CREATE TABLE IF NOT EXISTS public.channel_message_pins (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  channel_id uuid NOT NULL REFERENCES public.channels(id) ON DELETE CASCADE,
  message_id uuid NOT NULL REFERENCES public.messages(id) ON DELETE CASCADE,
  pinned_by_staff_id uuid NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT channel_message_pins_one_per_message UNIQUE (message_id)
);

CREATE INDEX IF NOT EXISTS channel_message_pins_channel_created_idx
  ON public.channel_message_pins(channel_id, created_at DESC);

ALTER TABLE public.channel_message_pins ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON public.channel_message_pins TO authenticated;

DROP POLICY IF EXISTS channel_message_pins_select ON public.channel_message_pins;
CREATE POLICY channel_message_pins_select ON public.channel_message_pins
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()) AND public.can_access_channel(channel_id));

DROP POLICY IF EXISTS channel_message_pins_insert ON public.channel_message_pins;
CREATE POLICY channel_message_pins_insert ON public.channel_message_pins
  FOR INSERT TO authenticated
  WITH CHECK (
    pinned_by_staff_id IN (SELECT id FROM public.get_current_staff())
    AND business_id IN (SELECT business_id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
    AND EXISTS (SELECT 1 FROM public.channels c WHERE c.id = channel_message_pins.channel_id AND c.business_id = channel_message_pins.business_id)
    AND EXISTS (SELECT 1 FROM public.messages m WHERE m.id = channel_message_pins.message_id AND m.channel_id = channel_message_pins.channel_id AND m.parent_id IS NULL)
  );

DROP POLICY IF EXISTS channel_message_pins_delete ON public.channel_message_pins;
CREATE POLICY channel_message_pins_delete ON public.channel_message_pins
  FOR DELETE TO authenticated
  USING (
    public.can_access_channel(channel_id)
    AND (pinned_by_staff_id IN (SELECT id FROM public.get_current_staff()) OR EXISTS (
      SELECT 1 FROM public.get_current_staff() current_staff
       WHERE current_staff.business_id = channel_message_pins.business_id
         AND current_staff.role IN ('owner', 'admin', 'manager')
    ))
  );
