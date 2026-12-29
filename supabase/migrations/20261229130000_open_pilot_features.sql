-- Pilot phase: make predictions and transfer impact analyses readable by all users.
-- Remove this migration's policies when paid access is enabled.
drop policy if exists predictions_free_or_premium_read on public.predictions;
create policy predictions_pilot_public_read on public.predictions
  for select to anon, authenticated using (true);

drop policy if exists transfer_impact_free_or_premium_read
  on public.transfer_impact_analyses;
create policy transfer_impact_pilot_public_read
  on public.transfer_impact_analyses
  for select to anon, authenticated using (true);
