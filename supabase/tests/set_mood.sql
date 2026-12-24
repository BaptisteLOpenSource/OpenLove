-- Run against local Supabase: psql "$DB_URL" -v ON_ERROR_STOP=1 -f supabase/tests/set_mood.sql
-- Rolled back at the end: no fixture survives. Any failed assert raises and stops the script.
begin;

insert into auth.users (id) values
  ('11111111-1111-7111-8111-111111111111'),
  ('22222222-2222-7222-8222-222222222222');
insert into public.couples (id, start_date) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '2020-01-01');
insert into public.couple_members (user_id, couple_id, role) values
  ('11111111-1111-7111-8111-111111111111', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'partner_a'),
  ('22222222-2222-7222-8222-222222222222', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'partner_b');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-7111-8111-111111111111"}', true);

-- Direct table writes are refused
do $$
begin
  begin
    insert into public.moods (couple_id, partner_id, day, mood)
    values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-7111-8111-111111111111', '2000-01-01', 'happy');
    raise exception 'FAIL: direct insert allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.moods set mood = 'sad';
    raise exception 'FAIL: direct update allowed';
  exception when insufficient_privilege then null;
  end;
end $$;

-- RPC writes today's Humeur for the caller, in the Couple time zone
select public.set_mood('happy');
select public.set_mood('sad');
do $$
declare
  v_rows int;
  v_mood text;
  v_day date;
begin
  select count(*), max(mood), max(day) into v_rows, v_mood, v_day
  from public.moods where partner_id = '11111111-1111-7111-8111-111111111111';
  if v_rows <> 1 then raise exception 'FAIL: expected 1 row, got %', v_rows; end if;
  if v_mood <> 'sad' then raise exception 'FAIL: upsert did not replace, mood=%', v_mood; end if;
  if v_day <> (now() at time zone 'Europe/Paris')::date then
    raise exception 'FAIL: day not computed in Couple time zone: %', v_day;
  end if;
end $$;

-- Invalid mood refused by the table check
do $$
begin
  begin
    perform public.set_mood('furious');
    raise exception 'FAIL: invalid mood accepted';
  exception when check_violation then null;
  end;
end $$;

-- Anonymous caller refused
reset role;
set local role anon;
do $$
begin
  begin
    perform public.set_mood('happy');
    raise exception 'FAIL: anon executed set_mood';
  exception when insufficient_privilege then null;
  end;
end $$;

rollback;
