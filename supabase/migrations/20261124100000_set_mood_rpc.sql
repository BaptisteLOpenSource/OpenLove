-- Clients never write moods: the day is computed server side in the Couple time zone.
drop policy "partners write their own mood" on public.moods;
drop policy "partners update their own mood" on public.moods;
revoke insert, update on public.moods from authenticated;

create or replace function public.set_mood(p_mood text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_couple uuid := private.my_couple_id();
  v_tz text;
begin
  if v_couple is null or auth.uid() is null then
    raise exception 'not a couple member' using errcode = '42501';
  end if;
  select time_zone into v_tz from public.couples where id = v_couple;
  insert into public.moods (couple_id, partner_id, day, mood)
  values (v_couple, auth.uid(), (now() at time zone v_tz)::date, p_mood)
  on conflict (partner_id, day) do update set mood = excluded.mood;
end;
$$;

revoke all on function public.set_mood(text) from public, anon;
grant execute on function public.set_mood(text) to authenticated;
