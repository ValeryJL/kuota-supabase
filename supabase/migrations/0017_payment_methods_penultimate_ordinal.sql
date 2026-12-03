-- 0017_payment_methods_penultimate_ordinal.sql
-- Allow -2 (penultimate) in payment_methods.closing_ordinal check constraint.

alter table public.payment_methods
  drop constraint if exists payment_methods_closing_ordinal_check;

alter table public.payment_methods
  add constraint payment_methods_closing_ordinal_check
  check (closing_ordinal is null or closing_ordinal in (1, 2, 3, 4, -2, -1));
