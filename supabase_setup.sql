-- Arabicbek uchun Supabase SQL sozlamasi
-- Ushbu kodni Supabase -> SQL Editor bo'limiga joylab Run tugmasini bosing.

create extension if not exists pgcrypto;

-- 1. PROFILES JADVALI
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique,
  email text,
  plan text not null default 'free',
  plan_until timestamptz,
  is_admin boolean not null default false,
  tokens bigint not null default 300,
  gems integer not null default 2,
  ice integer not null default 1,
  streak integer not null default 0,
  best_streak integer not null default 0,
  minutes double precision not null default 0,
  unlocked text not null default '',
  avatar text,
  days jsonb not null default '{}'::jsonb,
  results jsonb not null default '{}'::jsonb,
  frozen text[] not null default '{}',
  processed_batches text[] not null default '{}',
  welcomed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Adminni tekshirish funksiyasi
create or replace function public.chat_is_admin()
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and (p.is_admin = true or lower(coalesce(p.email, '')) = 'dxabibilloyev@gmail.com')
  )
  or lower(coalesce(auth.jwt() ->> 'email', '')) = 'dxabibilloyev@gmail.com';
$$;
revoke all on function public.chat_is_admin() from public;
grant execute on function public.chat_is_admin() to authenticated;

-- Yangi foydalanuvchi ro'yxatdan o'tganda avtomatik profil ochish
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text;
begin
  v_name := nullif(trim(coalesce(new.raw_user_meta_data ->> 'username', '')), '');
  if v_name is null then
    v_name := split_part(coalesce(new.email, 'user'), '@', 1);
  end if;
  insert into public.profiles (id, username, email, is_admin)
  values (
    new.id,
    v_name,
    new.email,
    lower(coalesce(new.email, '')) = 'dxabibilloyev@gmail.com'
  )
  on conflict (id) do update
    set email = excluded.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Oddiy foydalanuvchi o'z balans va tarifini to'g'ridan-to'g'ri o'zgartira olmasligi uchun himoya
create or replace function public.guard_profile_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if current_setting('role', true) = 'authenticated' and not public.chat_is_admin() then
    new.plan := old.plan;
    new.plan_until := old.plan_until;
    new.is_admin := old.is_admin;
    new.tokens := old.tokens;
    new.gems := old.gems;
    new.ice := old.ice;
    new.unlocked := old.unlocked;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_guard_profile_fields on public.profiles;
create trigger trg_guard_profile_fields
  before update on public.profiles
  for each row execute function public.guard_profile_fields();

drop policy if exists "profiles_select_auth" on public.profiles;
create policy "profiles_select_auth" on public.profiles
  for select to authenticated using (true);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- 2. LESSONS JADVALI (Admin Word .docx darslari va imtihonlar)
create table if not exists public.lessons (
  level text not null,
  slot integer not null,
  title text,
  data jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (level, slot)
);

alter table public.lessons enable row level security;

drop policy if exists "lessons_select_all" on public.lessons;
create policy "lessons_select_all" on public.lessons
  for select to anon, authenticated using (true);

drop policy if exists "lessons_admin_write" on public.lessons;
create policy "lessons_admin_write" on public.lessons
  for all to authenticated
  using (public.chat_is_admin())
  with check (public.chat_is_admin());

-- 3. ORDERS JADVALI
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  username text,
  kind text not null,
  amount integer not null default 1,
  price integer not null default 0,
  receipt text,
  status text not null default 'pending',
  request_id text unique,
  created_at timestamptz not null default now()
);

alter table public.orders enable row level security;

drop policy if exists "orders_select_own_or_admin" on public.orders;
create policy "orders_select_own_or_admin" on public.orders
  for select to authenticated
  using (user_id = auth.uid() or public.chat_is_admin());

drop policy if exists "orders_insert_own" on public.orders;
create policy "orders_insert_own" on public.orders
  for insert to authenticated
  with check (user_id = auth.uid() or public.chat_is_admin());

drop policy if exists "orders_admin_update" on public.orders;
create policy "orders_admin_update" on public.orders
  for update to authenticated
  using (public.chat_is_admin())
  with check (public.chat_is_admin());

-- 4. CHAT MESSAGES JADVALI
create table if not exists public.chat_messages (
  id bigserial primary key,
  request_id text unique,
  user_id uuid not null references public.profiles(id) on delete cascade,
  from_admin boolean not null default false,
  body text not null check (length(trim(body)) > 0 and length(body) <= 1000),
  delivered_at timestamptz,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_chat_messages_user_id on public.chat_messages (user_id, id desc);
alter table public.chat_messages enable row level security;

drop policy if exists "chat_select" on public.chat_messages;
create policy "chat_select" on public.chat_messages
  for select to authenticated
  using (user_id = auth.uid() or public.chat_is_admin());

drop policy if exists "chat_insert" on public.chat_messages;
create policy "chat_insert" on public.chat_messages
  for insert to authenticated
  with check (
    (user_id = auth.uid() and from_admin = false)
    or public.chat_is_admin()
  );

-- 5. AVATAR VA REYTING RPC FUNKSIYALARI
create or replace function public.set_my_avatar(p_avatar text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_val text := coalesce(p_avatar, '');
begin
  if v_uid is null then raise exception 'Kirish kerak'; end if;
  if length(v_val) > 120000 then raise exception 'Rasm juda katta'; end if;
  update public.profiles set avatar = nullif(v_val, '') where id = v_uid;
end;
$$;
revoke all on function public.set_my_avatar(text) from public;
grant execute on function public.set_my_avatar(text) to authenticated;

create or replace function public.leaderboard_plans()
returns table (
  id uuid,
  username text,
  tokens bigint,
  streak integer,
  minutes double precision,
  plan text,
  plan_until timestamptz,
  avatar text,
  is_admin boolean
)
language sql
security definer
stable
set search_path = public
as $$
  select p.id, p.username, coalesce(p.tokens,0)::bigint, coalesce(p.streak,0)::integer,
         coalesce(p.minutes,0)::double precision, coalesce(p.plan,'free'), p.plan_until, p.avatar, p.is_admin
  from public.profiles p
  order by coalesce(p.streak,0) desc, coalesce(p.tokens,0) desc
  limit 300;
$$;
revoke all on function public.leaderboard_plans() from public;
grant execute on function public.leaderboard_plans() to authenticated;

create or replace function public.leaderboard2()
returns table (
  id uuid,
  username text,
  tokens bigint,
  streak integer,
  minutes double precision,
  plan text,
  plan_until timestamptz,
  avatar text
)
language sql
security definer
stable
set search_path = public
as $$
  select p.id, p.username, coalesce(p.tokens,0)::bigint, coalesce(p.streak,0)::integer,
         coalesce(p.minutes,0)::double precision, coalesce(p.plan,'free'), p.plan_until, p.avatar
  from public.profiles p
  order by coalesce(p.tokens,0) desc
  limit 300;
$$;
revoke all on function public.leaderboard2() from public;
grant execute on function public.leaderboard2() to authenticated;

-- 6. PROGRES VA MARRA SINXRONIZATSIYASI
create or replace function public.sync_account_progress(
  p_device text default null,
  p_day text default null,
  p_days jsonb default '{}'::jsonb,
  p_results jsonb default '{}'::jsonb,
  p_batch text default null,
  p_batch_days jsonb default '{}'::jsonb,
  p_plus integer default 0,
  p_minus integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles%rowtype;
  v_days jsonb;
  v_res jsonb;
  v_k text;
  v_cur jsonb;
  v_inc jsonb;
  v_tot_secs double precision := 0;
  v_welcome boolean := false;
  v_streak integer := 0;
  v_best integer := 0;
  v_d date;
  v_ds text;
  v_t integer;
  v_done_today boolean := false;
begin
  if v_uid is null then raise exception 'Kirish kerak'; end if;

  select * into v_prof from public.profiles where id = v_uid for update;
  if not found then
    insert into public.profiles (id, email, is_admin)
    values (v_uid, auth.jwt() ->> 'email', lower(coalesce(auth.jwt() ->> 'email', '')) = 'dxabibilloyev@gmail.com')
    returning * into v_prof;
  end if;

  if not v_prof.welcomed then
    v_welcome := true;
    v_prof.welcomed := true;
  end if;

  v_days := coalesce(v_prof.days, '{}'::jsonb);
  v_res := coalesce(v_prof.results, '{}'::jsonb);

  -- Natijalarni birlashtirish (har bir kalit uchun maksimal qiymat saqlanadi)
  for v_k in select jsonb_object_keys(coalesce(p_results, '{}'::jsonb)) loop
    if jsonb_typeof(p_results -> v_k) = 'number' then
      v_res := jsonb_set(
        v_res,
        array[v_k],
        to_jsonb(greatest(coalesce((v_res ->> v_k)::numeric, 0), (p_results ->> v_k)::numeric)),
        true
      );
    end if;
  end loop;

  -- Kunlik faollikni qo'shish (idempotent batch)
  if p_batch is not null and not (p_batch = any(coalesce(v_prof.processed_batches, '{}'))) then
    v_prof.tokens := greatest(0, v_prof.tokens + greatest(0, coalesce(p_plus, 0)) - greatest(0, coalesce(p_minus, 0)));
    for v_k in select jsonb_object_keys(coalesce(p_batch_days, '{}'::jsonb)) loop
      v_cur := coalesce(v_days -> v_k, '{"q":0,"c":0,"t":0}'::jsonb);
      v_t := coalesce((v_cur ->> 't')::integer, 0) + greatest(0, coalesce((p_batch_days ->> v_k)::integer, 0));
      v_days := jsonb_set(v_days, array[v_k], jsonb_set(v_cur, '{t}', to_jsonb(v_t)), true);
    end loop;
    v_prof.processed_batches := (array_append(coalesce(v_prof.processed_batches, '{}'), p_batch))[1:200];
  end if;

  -- Qurilmadagi kunlar bilan sinxronlash
  for v_k in select jsonb_object_keys(coalesce(p_days, '{}'::jsonb)) loop
    v_cur := coalesce(v_days -> v_k, '{"q":0,"c":0,"t":0}'::jsonb);
    v_inc := p_days -> v_k;
    v_days := jsonb_set(
      v_days,
      array[v_k],
      jsonb_build_object(
        'q', greatest(coalesce((v_cur->>'q')::integer,0), coalesce((v_inc->>'q')::integer,0)),
        'c', greatest(coalesce((v_cur->>'c')::integer,0), coalesce((v_inc->>'c')::integer,0)),
        't', greatest(coalesce((v_cur->>'t')::integer,0), coalesce((v_inc->>'t')::integer,0))
      ),
      true
    );
  end loop;

  -- Jami daqiqa va marra hisoblash
  for v_k in select jsonb_object_keys(v_days) loop
    v_tot_secs := v_tot_secs + coalesce((v_days -> v_k ->> 't')::double precision, 0);
  end loop;

  v_d := coalesce(nullif(p_day, '')::date, current_date);
  v_ds := to_char(v_d, 'YYYY-MM-DD');
  v_done_today := coalesce((v_days -> v_ds ->> 't')::integer, 0) >= 300;
  if not v_done_today then
    v_d := v_d - 1;
  end if;
  loop
    v_ds := to_char(v_d, 'YYYY-MM-DD');
    if coalesce((v_days -> v_ds ->> 't')::integer, 0) >= 300 then
      v_streak := v_streak + 1;
      v_d := v_d - 1;
    elsif v_ds = any(coalesce(v_prof.frozen, '{}')) then
      v_d := v_d - 1;
    else
      exit;
    end if;
    exit when v_streak > 2000;
  end loop;

  v_best := greatest(coalesce(v_prof.best_streak, 0), v_streak);

  update public.profiles
  set days = v_days,
      results = v_res,
      tokens = v_prof.tokens,
      streak = v_streak,
      best_streak = v_best,
      minutes = round((v_tot_secs / 60.0)::numeric, 1)::double precision,
      processed_batches = v_prof.processed_batches,
      welcomed = v_prof.welcomed
  where id = v_uid;

  return jsonb_build_object(
    'tokens', v_prof.tokens,
    'gems', v_prof.gems,
    'ice', v_prof.ice,
    'streak', v_streak,
    'best', v_best,
    'live', v_streak,
    'burned', false,
    'lost', 0,
    'unlocked', v_prof.unlocked,
    'results', v_res,
    'other_days', v_days,
    'frozen', to_jsonb(coalesce(v_prof.frozen, '{}')),
    'welcome', v_welcome
  );
end;
$$;
revoke all on function public.sync_account_progress(text, text, jsonb, jsonb, text, jsonb, integer, integer) from public;
grant execute on function public.sync_account_progress(text, text, jsonb, jsonb, text, jsonb, integer, integer) to authenticated;

-- 7. HAMYON VA OLMOS RPC FUNKSIYALARI
create or replace function public.use_account_wallet(p_action text, p_amount integer default 1)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles%rowtype;
  v_cost integer;
begin
  if v_uid is null then raise exception 'Kirish kerak'; end if;
  if coalesce(p_amount, 0) < 1 or p_amount > 20 then raise exception 'Noto‘g‘ri miqdor'; end if;
  select * into v_prof from public.profiles where id = v_uid for update;

  if p_action = 'ice' then
    v_cost := 100 * p_amount;
    if v_prof.tokens < v_cost then raise exception 'Token yetarli emas'; end if;
    v_prof.tokens := v_prof.tokens - v_cost;
    v_prof.ice := v_prof.ice + p_amount;
  elsif p_action = 'gem' then
    v_cost := 200 * p_amount;
    if v_prof.tokens < v_cost then raise exception 'Token yetarli emas'; end if;
    v_prof.tokens := v_prof.tokens - v_cost;
    v_prof.gems := v_prof.gems + p_amount;
  else
    raise exception 'Noma''lum amal';
  end if;

  update public.profiles set tokens = v_prof.tokens, ice = v_prof.ice, gems = v_prof.gems where id = v_uid;
  return jsonb_build_object('tokens', v_prof.tokens, 'gems', v_prof.gems, 'ice', v_prof.ice, 'unlocked', v_prof.unlocked);
end;
$$;
revoke all on function public.use_account_wallet(text, integer) from public;
grant execute on function public.use_account_wallet(text, integer) to authenticated;

create or replace function public.unlock_plan_lesson(p_key text, p_cost integer)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles%rowtype;
  v_arr text[];
  v_spent integer := 0;
  v_item text;
  v_entry text;
begin
  if v_uid is null then raise exception 'Kirish kerak'; end if;
  if p_cost not in (1, 2) then raise exception 'Noto‘g‘ri narx'; end if;
  select * into v_prof from public.profiles where id = v_uid for update;
  v_arr := string_to_array(coalesce(v_prof.unlocked, ''), ',');

  foreach v_item in array coalesce(v_arr, '{}') loop
    if v_item <> '' then
      if split_part(v_item, '#', 1) = p_key then
        return jsonb_build_object('gems', v_prof.gems, 'unlocked', v_prof.unlocked);
      end if;
      v_spent := v_spent + coalesce(nullif(split_part(v_item, '#', 2), '')::integer, 1);
    end if;
  end loop;

  if greatest(0, v_prof.gems - v_spent) < p_cost then
    raise exception 'Olmos yetarli emas';
  end if;

  v_entry := p_key || case when p_cost = 2 then '#2' else '' end;
  v_prof.unlocked := case when coalesce(v_prof.unlocked, '') = '' then v_entry else v_prof.unlocked || ',' || v_entry end;
  update public.profiles set unlocked = v_prof.unlocked where id = v_uid;
  return jsonb_build_object('gems', v_prof.gems, 'unlocked', v_prof.unlocked);
end;
$$;
revoke all on function public.unlock_plan_lesson(text, integer) from public;
grant execute on function public.unlock_plan_lesson(text, integer) to authenticated;

-- 8. ADMIN TARIF, SOVG'A VA BUYURTMA FUNKSIYALARI
create or replace function public.admin_change_plan(p_user_id uuid, p_plan text, p_grant boolean default true)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_prof public.profiles%rowtype;
  v_base timestamptz;
begin
  if not public.chat_is_admin() then raise exception 'Faqat admin uchun'; end if;
  select * into v_prof from public.profiles where id = p_user_id for update;
  if not found then raise exception 'Foydalanuvchi topilmadi'; end if;

  if not p_grant then
    update public.profiles set plan = 'free', plan_until = null where id = p_user_id;
  else
    if p_plan not in ('pro', 'plus', 'pro_plus') then raise exception 'Noto‘g‘ri tarif'; end if;
    v_base := greatest(now(), coalesce(v_prof.plan_until, now()));
    update public.profiles
    set plan = p_plan, plan_until = v_base + interval '30 days'
    where id = p_user_id;
  end if;
end;
$$;
revoke all on function public.admin_change_plan(uuid, text, boolean) from public;
grant execute on function public.admin_change_plan(uuid, text, boolean) to authenticated;

create or replace function public.send_admin_reward(p_user_id uuid, p_kind text, p_amount integer, p_request_id text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uname text;
begin
  if not public.chat_is_admin() then raise exception 'Faqat admin uchun'; end if;
  if p_kind not in ('tokens', 'gems') or coalesce(p_amount, 0) <= 0 then raise exception 'Noto‘g‘ri sovg‘a'; end if;
  if exists (select 1 from public.orders where request_id = p_request_id) then return; end if;

  select username into v_uname from public.profiles where id = p_user_id;
  if not found then raise exception 'Foydalanuvchi topilmadi'; end if;

  insert into public.orders (user_id, username, kind, amount, price, status, request_id)
  values (p_user_id, v_uname, p_kind, p_amount, 0, 'redeemed', p_request_id);

  if p_kind = 'tokens' then
    update public.profiles set tokens = tokens + p_amount where id = p_user_id;
  else
    update public.profiles set gems = gems + p_amount where id = p_user_id;
  end if;
end;
$$;
revoke all on function public.send_admin_reward(uuid, text, integer, text) from public;
grant execute on function public.send_admin_reward(uuid, text, integer, text) to authenticated;

create or replace function public.admin_approve_plan_order(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ord public.orders%rowtype;
  v_prof public.profiles%rowtype;
  v_base timestamptz;
begin
  if not public.chat_is_admin() then raise exception 'Faqat admin uchun'; end if;
  select * into v_ord from public.orders where id = p_id for update;
  if not found or v_ord.status <> 'pending' then raise exception 'Buyurtma topilmadi'; end if;

  select * into v_prof from public.profiles where id = v_ord.user_id for update;
  v_base := greatest(now(), coalesce(v_prof.plan_until, now()));
  update public.profiles
  set plan = 'pro_plus', plan_until = v_base + (greatest(1, v_ord.amount) * interval '30 days')
  where id = v_ord.user_id;
  update public.orders set status = 'approved' where id = p_id;
end;
$$;
revoke all on function public.admin_approve_plan_order(uuid) from public;
grant execute on function public.admin_approve_plan_order(uuid) to authenticated;

create or replace function public.redeem_reward_order(p_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_ord public.orders%rowtype;
begin
  if v_uid is null then raise exception 'Kirish kerak'; end if;
  select * into v_ord from public.orders where id = p_id and user_id = v_uid for update;
  if not found or v_ord.status <> 'approved' then return false; end if;

  if v_ord.kind = 'tokens' then
    update public.profiles set tokens = tokens + v_ord.amount where id = v_uid;
  elsif v_ord.kind = 'gems' then
    update public.profiles set gems = gems + v_ord.amount where id = v_uid;
  else
    return false;
  end if;

  update public.orders set status = 'redeemed' where id = p_id;
  return true;
end;
$$;
revoke all on function public.redeem_reward_order(uuid) from public;
grant execute on function public.redeem_reward_order(uuid) to authenticated;

-- 9. ADMIN CHAT RPC FUNKSIYALARI
create or replace function public.chat_inbox(p_before bigint default null)
returns table (
  id bigint,
  user_id uuid,
  username text,
  body text,
  created_at timestamptz
)
language sql
security definer
stable
set search_path = public
as $$
  with latest as (
    select distinct on (m.user_id) m.id, m.user_id, m.body, m.created_at
    from public.chat_messages m
    order by m.user_id, m.id desc
  )
  select l.id, l.user_id, p.username, l.body, l.created_at
  from latest l
  left join public.profiles p on p.id = l.user_id
  where public.chat_is_admin()
    and (p_before is null or l.id < p_before)
  order by l.id desc
  limit 30;
$$;
revoke all on function public.chat_inbox(bigint) from public;
grant execute on function public.chat_inbox(bigint) to authenticated;

create or replace function public.chat_receipts(p_read_ids bigint[] default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_adm boolean := public.chat_is_admin();
begin
  if v_uid is null then return; end if;
  update public.chat_messages
  set delivered_at = coalesce(delivered_at, now())
  where delivered_at is null
    and ((v_adm and from_admin = false) or (not v_adm and user_id = v_uid and from_admin = true));

  if p_read_ids is not null and array_length(p_read_ids, 1) > 0 then
    update public.chat_messages
    set read_at = coalesce(read_at, now()),
        delivered_at = coalesce(delivered_at, now())
    where id = any(p_read_ids)
      and ((v_adm and from_admin = false) or (not v_adm and user_id = v_uid and from_admin = true));
  end if;
end;
$$;
revoke all on function public.chat_receipts(bigint[]) from public;
grant execute on function public.chat_receipts(bigint[]) to authenticated;
