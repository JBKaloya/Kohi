-- Potassium beside the four other ions, and the drops of each concentrate in a
-- home water recipe: [{"mineral": "magnesium", "count": 3}].
-- Null reads as before.

alter table public.water_profiles
  add column if not exists potassium double precision,
  add column if not exists drops jsonb;
