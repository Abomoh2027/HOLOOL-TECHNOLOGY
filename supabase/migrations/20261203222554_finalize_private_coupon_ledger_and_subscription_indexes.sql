CREATE POLICY coupon_redemptions_service_role_only
ON app_private.coupon_redemptions
FOR ALL TO service_role
USING (true)
WITH CHECK (true);

CREATE INDEX IF NOT EXISTS idx_subscriptions_updated_by
ON public.subscriptions(updated_by);
