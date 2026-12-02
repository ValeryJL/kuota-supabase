-- 0006_card_billing_rules.sql
-- Support nth-weekday closing rules (e.g. 3rd Thursday + 13 days for BNA) and card network metadata

alter table public.payment_methods
  add column network text not null default 'other',
  add column closing_rule_type text not null default 'fixed_day'
    check (closing_rule_type in ('fixed_day', 'nth_weekday')),
  add column closing_ordinal smallint
    check (closing_ordinal is null or closing_ordinal in (1, 2, 3, 4, -1)),
  add column closing_weekday smallint
    check (closing_weekday is null or closing_weekday between 0 and 6),
  add column due_offset_days smallint
    check (due_offset_days is null or due_offset_days between 1 and 31);
