-- Fix: infinite recursion in RLS for household_member (42P17).
-- Policies must not subquery the same table they protect. Use SECURITY DEFINER
-- helpers that bypass RLS when checking membership.

-- ---------------------------------------------------------------------------
-- Helper functions (bypass RLS; read raw household_member)
-- ---------------------------------------------------------------------------

create or replace function public.auth_is_member_of_household(p_household_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1
    from public.household_member hm
    where hm.household_id = p_household_id
      and hm.user_id = auth.uid()
  );
$$;

create or replace function public.auth_shares_household_with(p_other_user_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1
    from public.household_member me
    inner join public.household_member peer
      on me.household_id = peer.household_id
    where me.user_id = auth.uid()
      and peer.user_id = p_other_user_id
  );
$$;

revoke all on function public.auth_is_member_of_household(uuid) from PUBLIC;
revoke all on function public.auth_shares_household_with(uuid) from PUBLIC;
grant execute on function public.auth_is_member_of_household(uuid) to authenticated;
grant execute on function public.auth_shares_household_with(uuid) to authenticated;
grant execute on function public.auth_is_member_of_household(uuid) to service_role;
grant execute on function public.auth_shares_household_with(uuid) to service_role;

-- ---------------------------------------------------------------------------
-- Recreate policies (no self-referential subquery on RLS table)
-- ---------------------------------------------------------------------------

drop policy if exists "household_select_member" on public.household;
create policy "household_select_member"
  on public.household
  for select
  to authenticated
  using (public.auth_is_member_of_household(household.id));

drop policy if exists "household_member_select_same" on public.household_member;
create policy "household_member_select_same"
  on public.household_member
  for select
  to authenticated
  using (public.auth_is_member_of_household(household_member.household_id));

drop policy if exists "profiles_select_household_peers" on public.profiles;
create policy "profiles_select_household_peers"
  on public.profiles
  for select
  to authenticated
  using (public.auth_shares_household_with(profiles.id));
