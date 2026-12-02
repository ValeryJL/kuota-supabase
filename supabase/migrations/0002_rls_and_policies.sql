-- 0002_rls_and_policies.sql
-- Strict Row Level Security (ISO 27001 / 27701 least-privilege isolation)

alter table public.profiles enable row level security;
alter table public.payment_methods enable row level security;
alter table public.work_months enable row level security;
alter table public.work_entries enable row level security;
alter table public.expense_plans enable row level security;
alter table public.expense_installments enable row level security;
alter table public.monthly_balances enable row level security;
alter table public.payment_allocations enable row level security;

-- Profiles: users can only read/update their own profile
create policy "profiles_select_own"
  on public.profiles for select
  using ((select auth.uid()) = id);

create policy "profiles_insert_own"
  on public.profiles for insert
  with check ((select auth.uid()) = id);

create policy "profiles_update_own"
  on public.profiles for update
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- Helper macro pattern: strict user_id isolation for all user-owned tables
create policy "payment_methods_all_own"
  on public.payment_methods for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "work_months_all_own"
  on public.work_months for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "work_entries_all_own"
  on public.work_entries for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "expense_plans_all_own"
  on public.expense_plans for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "expense_installments_all_own"
  on public.expense_installments for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "monthly_balances_all_own"
  on public.monthly_balances for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "payment_allocations_all_own"
  on public.payment_allocations for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Auto-create profile and default payment methods on new user signup
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, privacy_accepted, privacy_accepted_at)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    coalesce((new.raw_user_meta_data->>'privacy_accepted')::boolean, false),
    case
      when coalesce((new.raw_user_meta_data->>'privacy_accepted')::boolean, false) then now()
      else null
    end
  );

  insert into public.payment_methods (user_id, name, due_day, color_hex)
  values
    (new.id, 'Alquiler',   1,  '#0EA5E9'),
    (new.id, 'bna master', 5,  '#EF4444'),
    (new.id, 'bna visa',   5,  '#3B82F6'),
    (new.id, 'carrefour',  5,  '#10B981'),
    (new.id, 'mama',       10, '#EC4899'),
    (new.id, 'mp vale',    10, '#8B5CF6'),
    (new.id, 'mp',         17, '#06B6D4'),
    (new.id, 'mp sofi',    17, '#F59E0B');

  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
