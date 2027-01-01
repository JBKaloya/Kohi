-- The dripper a recipe is written for, and its grind as a number on a grinder
-- of the kit. Null reads as before: the method alone, and `grind_label`.
-- The valve of a Switch travels inside `steps`, which is already jsonb.

alter table public.recipes
  add column if not exists brewer_type text,
  add column if not exists grind jsonb;
