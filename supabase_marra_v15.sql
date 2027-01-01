
begin;
create schema marra_private;
revoke all on schema marra_private from public, anon, authenticated;
grant usage on schema marra_private to authenticated;

create table marra_private.wallet (
 user_id uuid primary key references auth.users(id) on delete cascade,
 username text not null,
 tokens bigint not null default 300,
 ice integer not null default 1 check (ice between 0 and 1000),
 enrolled_at timestamptz not null,
 usage_anchor timestamptz not null,
 idle_anchor timestamptz not null,
 last_active timestamptz not null,
 last_ping timestamptz,
 expired boolean not null default false,
 day date not null,
 seconds integer not null default 0 check(seconds between 0 and 86400),
 total_seconds bigint not null default 0,
 streak integer not null default 0,
 best integer not null default 0,
 active_days integer not null default 0
);
create table marra_private.days (
 user_id uuid not null references marra_private.wallet(user_id) on delete cascade,
 day date not null,
 seconds integer not null default 0 check(seconds between 0 and 86400),
 frozen boolean not null default false,
 primary key(user_id, day)
);
create table marra_private.ice_purchases (
 user_id uuid not null references marra_private.wallet(user_id) on delete cascade,
 request_id uuid not null,
 amount integer not null check(amount in (1,3)),
 primary key(user_id,request_id)
);
alter table marra_private.wallet enable row level security;
alter table marra_private.days enable row level security;
alter table marra_private.ice_purchases enable row level security;
revoke all on all tables in schema marra_private from public, anon, authenticated;
create index marra_wallet_day on marra_private.wallet(day);
-- Exact accounting by server time. Apply charges before and after the one-time 72h reset in chronological order.
create function marra_private.charge(w marra_private.wallet, at_time timestamptz)
returns marra_private.wallet language plpgsql immutable set search_path='' as $$
declare u bigint; i bigint; before_u bigint; before_i bigint; expiry timestamptz;
begin
 u:=greatest(0,floor(extract(epoch from (at_time-w.usage_anchor))/3600)::bigint);
 i:=greatest(0,floor(extract(epoch from (at_time-w.idle_anchor))/3600)::bigint);
 expiry:=w.last_active+interval '72 hours';
 if not w.expired and at_time>=expiry then
   before_u:=least(u,greatest(0,floor(extract(epoch from (expiry-w.usage_anchor))/3600)::bigint));
   before_i:=least(i,greatest(0,floor(extract(epoch from (expiry-w.idle_anchor))/3600)::bigint));
   w.tokens:=least(0::bigint,w.tokens-before_u-before_i)-(u-before_u)-(i-before_i);
   w.expired:=true;
 else w.tokens:=w.tokens-u-i;
 end if;
 w.usage_anchor:=w.usage_anchor+u*interval '1 hour';
 w.idle_anchor:=w.idle_anchor+i*interval '1 hour';
 return w;
end $$;

create function marra_private.enroll(uid uuid, at_time timestamptz)
returns void language sql set search_path='' as $$
 insert into marra_private.wallet(user_id,username,enrolled_at,usage_anchor,idle_anchor,last_active,day)
 select id,case when coalesce(raw_user_meta_data->>'username','') ~ '^[A-Za-z0-9_.]{3,24}$' then raw_user_meta_data->>'username' else 'user_'||left(replace(id::text,'-',''),12) end,
 at_time,at_time,at_time,at_time,(at_time at time zone 'Asia/Tashkent')::date
 from auth.users where id=uid
 on conflict(user_id) do nothing;
$$;

create function marra_private.settle(uid uuid, at_time timestamptz)
returns marra_private.wallet language plpgsql set search_path='' as $$
declare w marra_private.wallet; today date; first_missed date; missed integer; freezes integer;
begin
 select * into strict w from marra_private.wallet where user_id=uid for update;
 -- Concurrent requests may have obtained their timestamp before another transaction.
 at_time:=greatest(at_time,w.usage_anchor,w.idle_anchor,w.last_active);
 w:=marra_private.charge(w,at_time);
 today:=(at_time at time zone 'Asia/Tashkent')::date;
 if today>w.day then
   first_missed:=w.day+case when w.seconds>=300 then 1 else 0 end;
   missed:=greatest(0,today-first_missed);
   freezes:=case when w.streak>0 then least(w.ice,missed) else 0 end;
   if freezes>0 then
     insert into marra_private.days(user_id,day,frozen)
       select uid,first_missed+g,true from generate_series(0,freezes-1) g
       on conflict(user_id,day) do update set frozen=true;
     w.ice:=w.ice-freezes;
   end if;
   if missed>freezes then w.streak:=0; end if;
   w.day:=today;w.seconds:=0;
 end if;
 update marra_private.wallet set tokens=w.tokens,ice=w.ice,usage_anchor=w.usage_anchor,idle_anchor=w.idle_anchor,
 expired=w.expired,day=w.day,seconds=w.seconds,streak=w.streak where user_id=uid;
 return w;
end $$;

create function marra_private.snapshot(w marra_private.wallet, at_time timestamptz)
returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('policy','hourly_v327','tokens',w.tokens,'ice',w.ice,'today',w.day,
 'seconds',w.seconds,'streak',w.streak,'best',w.best,'active_days',w.active_days,
 'total_seconds',w.total_seconds,'started',(w.enrolled_at at time zone 'Asia/Tashkent')::date,
 'updated_at',at_time,
 'usage_remaining',greatest(0,ceil(extract(epoch from (w.usage_anchor+interval '1 hour'-at_time)))::integer),
 'idle_remaining',greatest(0,ceil(extract(epoch from (w.idle_anchor+interval '1 hour'-at_time)))::integer),
 'expiry_remaining',case when w.expired then null else greatest(0,ceil(extract(epoch from (w.last_active+interval '72 hours'-at_time)))::integer) end,
 'days',coalesce((select jsonb_object_agg(d.day::text,jsonb_build_object('t',d.seconds,'fz',d.frozen)) from marra_private.days d where d.user_id=w.user_id and d.day>=w.day-95),'{}'::jsonb))
$$;

-- No caller-controlled dates, seconds, balances, usernames, or user IDs.
create function marra_private.sync(p_action text, p_amount integer, p_request uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); t timestamptz; w marra_private.wallet; delta integer; old_seconds integer;
begin
 if uid is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_action is null or p_action not in ('state','active','pause','ice') then raise exception 'Invalid action';end if;
 perform marra_private.enroll(uid,clock_timestamp());
 -- Capture time after locking, to prevent parallel/replayed requests double-counting.
 perform 1 from marra_private.wallet where user_id=uid for update;
 t:=clock_timestamp();w:=marra_private.settle(uid,t);
 if p_action='active' then
   if w.last_ping is null or t-w.last_ping>interval '15 seconds' then
     w.last_ping:=t;
   elsif t-w.last_ping>=interval '4 seconds' then
     delta:=least(10,floor(extract(epoch from(t-w.last_ping)))::integer,86400-w.seconds);
     old_seconds:=w.seconds;
     w.last_ping:=t;
     if delta>0 then
       w.last_active:=t;w.idle_anchor:=t;w.expired:=false;
       w.seconds:=w.seconds+delta;w.total_seconds:=w.total_seconds+delta;
       if old_seconds<300 and w.seconds>=300 then
         w.tokens:=w.tokens+5;w.streak:=w.streak+1;w.best:=greatest(w.best,w.streak);w.active_days:=w.active_days+1;
       end if;
       insert into marra_private.days(user_id,day,seconds) values(uid,w.day,w.seconds)
         on conflict(user_id,day) do update set seconds=excluded.seconds;
     end if;
   end if;
 elsif p_action='pause' then w.last_ping:=null;
 elsif p_action='ice' then
   if p_amount is null or p_amount not in (1,3) or p_request is null then raise exception 'Invalid purchase';end if;
   if not exists(select 1 from marra_private.ice_purchases where user_id=uid and request_id=p_request) then
     if w.tokens<p_amount*100 then raise exception 'Token yetarli emas';end if;
     if w.ice+p_amount>1000 then raise exception 'Muz chegarasi';end if;
     insert into marra_private.ice_purchases values(uid,p_request,p_amount);
     w.tokens:=w.tokens-p_amount*100;w.ice:=w.ice+p_amount;
   end if;
 end if;
 update marra_private.wallet set tokens=w.tokens,ice=w.ice,last_ping=w.last_ping,last_active=w.last_active,
 idle_anchor=w.idle_anchor,expired=w.expired,seconds=w.seconds,total_seconds=w.total_seconds,streak=w.streak,best=w.best,active_days=w.active_days where user_id=uid;
 return marra_private.snapshot(w,t);
end $$;

create function marra_private.leaderboard(p_sort text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid();t timestamptz:=clock_timestamp(); today date:=(t at time zone 'Asia/Tashkent')::date;
begin
 if uid is null then raise exception 'Authentication required' using errcode='42501';end if;
 if p_sort is null or p_sort not in ('streak','tokens','minutes') then raise exception 'Invalid sort';end if;
 return (with projected as(
   select w.user_id,w.username,(marra_private.charge(w,t)).tokens as tokens,
   case when greatest(0,today-w.day-case when w.seconds>=300 then 1 else 0 end)>w.ice then 0 else w.streak end as streak,
   w.total_seconds/60.0 as minutes
   from marra_private.wallet w
 ), ranked as (
 select *,row_number() over(order by
 case when p_sort='streak' then streak end desc nulls last,
 case when p_sort='tokens' then tokens end desc nulls last,
 case when p_sort='minutes' then minutes end desc nulls last,
 tokens desc,streak desc,user_id) as rank from projected
 )
 select coalesce(jsonb_agg(jsonb_build_object('username',username,'tokens',tokens,'streak',streak,'minutes',minutes,'rank',rank,'me',user_id=uid) order by rank),'[]'::jsonb)
 from ranked where rank<=100 or user_id=uid);
end $$;

-- Private maintenance: periodic server-side settlement even while apps are closed.
create function marra_private.settle_all()
returns void language plpgsql set search_path='' as $$
declare u uuid;t timestamptz:=clock_timestamp();
begin
 for u in select user_id from marra_private.wallet where usage_anchor<=t-interval '1 hour'
 or idle_anchor<=t-interval '1 hour' or (not expired and last_active<=t-interval '72 hours')
 or day<(t at time zone 'Asia/Tashkent')::date for update skip locked loop
   perform marra_private.settle(u,t);
 end loop;
end $$;

revoke all on all functions in schema marra_private from public, anon, authenticated;
grant execute on function marra_private.sync(text,integer,uuid), marra_private.leaderboard(text) to authenticated;
create function public.ar_marra_sync(p_action text default 'state',p_amount integer default null,p_request uuid default null)
returns jsonb language sql security invoker set search_path='' as $$ select marra_private.sync(p_action,p_amount,p_request) $$;
create function public.ar_marra_leaderboard(p_sort text default 'streak')
returns jsonb language sql security invoker set search_path='' as $$ select marra_private.leaderboard(p_sort) $$;
revoke all on function public.ar_marra_sync(text,integer,uuid),public.ar_marra_leaderboard(text) from public,anon,authenticated;
grant execute on function public.ar_marra_sync(text,integer,uuid),public.ar_marra_leaderboard(text) to authenticated;
-- Existing accounts receive starting wallet from activation, not retroactive debt.
select marra_private.enroll(id,statement_timestamp()) from auth.users;
notify pgrst,'reload schema';
commit;

begin;
create extension if not exists pg_cron;
select cron.schedule('arabicbek-marra-settle-v15','* * * * *','select marra_private.settle_all();');
commit;