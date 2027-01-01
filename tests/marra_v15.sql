
begin;
do $$
declare w marra_private.wallet; t timestamptz:='2027-01-01 00:00:00+00'; uid uuid; r jsonb; req uuid:=gen_random_uuid(); before bigint;
begin
 w.tokens:=300;w.usage_anchor:=t;w.idle_anchor:=t;w.last_active:=t;w.expired:=false;
 w:=marra_private.charge(w,t+interval '24 hours'); if w.tokens<>252 then raise exception '24h expected 252, got %',w.tokens;end if;
 w:=marra_private.charge(w,t+interval '72 hours'); if w.tokens<>0 or not w.expired then raise exception '72h reset';end if;
 w:=marra_private.charge(w,t+interval '73 hours'); if w.tokens<>-2 then raise exception 'post reset';end if;
 w.tokens:=-50;w.usage_anchor:=t;w.idle_anchor:=t;w.last_active:=t;w.expired:=false;
 w:=marra_private.charge(w,t+interval '80 hours'); if w.tokens<>-210 then raise exception 'debt retained %',w.tokens;end if;
 w.tokens:=300;w.usage_anchor:=t;w.idle_anchor:=t+interval '59 minutes';w.last_active:=w.idle_anchor;w.expired:=false;
 w:=marra_private.charge(w,t+interval '1 hour');if w.tokens<>299 then raise exception 'active usage only';end if;
 select id into strict uid from auth.users limit 1;
 perform set_config('request.jwt.claim.sub',uid::text,true);
 r:=public.ar_marra_sync('state',null,null);if r->>'policy'<>'hourly_v327' then raise exception 'state';end if;
 update marra_private.wallet set tokens=300,streak=0,best=0,active_days=0,seconds=295,last_ping=clock_timestamp()-interval '6 sec' where user_id=uid;
 r:=public.ar_marra_sync('active',null,null); if (r->>'seconds')::int<300 or (r->>'streak')::int<>1 then raise exception 'daily bonus';end if;
 before:=(r->>'tokens')::bigint;
 r:=public.ar_marra_sync('active',null,null);if (r->>'tokens')::bigint<>before then raise exception 'duplicate reward';end if;
 r:=public.ar_marra_sync('ice',1,req);if (r->>'tokens')::bigint<>before-100 then raise exception 'purchase';end if;
 r:=public.ar_marra_sync('ice',1,req);if (r->>'tokens')::bigint<>before-100 then raise exception 'replay';end if;
 r:=public.ar_marra_leaderboard('tokens');if jsonb_typeof(r)<>'array' or jsonb_array_length(r)<1 then raise exception 'leaderboard';end if;
 if has_function_privilege('anon','public.ar_marra_sync(text,integer,uuid)','EXECUTE') or has_table_privilege('authenticated','marra_private.wallet','UPDATE') or has_function_privilege('authenticated','marra_private.settle(uuid,timestamptz)','EXECUTE') then raise exception 'grants unsafe';end if;
end $$;
select 'PASS: hourly fee/idle/72h/negative balance/active/duplicate/ice/leaderboard/privileges' as result;
rollback;