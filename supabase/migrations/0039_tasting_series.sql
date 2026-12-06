-- A later cup of a coffee already tasted points at the first review of that
-- series. The app copies the root id, so a third cup does not form a chain.
-- No foreign key: tastings are soft-deleted, and a row can arrive before the
-- one it points at. Existing rows stay null and read as their own series.

alter table public.tastings
  add column if not exists first_tasting_id uuid;
