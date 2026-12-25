-- Femkamp, oppdatering 3: gjør rommene klare for Flukten.
-- Kjøres etter den første rom-oppdateringen. Den tåler å bli kjørt flere ganger.
-- Lim hele teksten inn i en NY, tom spørring i Supabase > SQL Editor og trykk Run.

alter table public.rooms add column if not exists kind text not null default 'quiz' check (kind in ('quiz', 'flukt'));

alter table public.room_scores drop constraint if exists room_scores_score_check;
alter table public.room_scores drop constraint if exists room_scores_max_check;
alter table public.room_scores add constraint room_scores_score_check check (score between 0 and 100000);
alter table public.room_scores add constraint room_scores_max_check check (max between 1 and 100000);

drop policy if exists room_scores_insert on public.room_scores;
create policy room_scores_insert on public.room_scores for insert to authenticated
  with check (user_id = auth.uid() and public.in_room(room_id)
    and exists (select 1 from public.rooms where id = room_id
      and now() < expires_at + (case when kind = 'flukt' then interval '10 minutes' else interval '20 minutes' end)));

drop function if exists public.create_room(text);
create or replace function public.create_room(room_name text, room_kind text default 'quiz') returns public.rooms
language plpgsql security definer set search_path = public as $$
declare r public.rooms; new_code text; tries int := 0;
begin
  if auth.uid() is null then raise exception 'Du må være logget inn'; end if;
  if room_kind not in ('quiz', 'flukt') then raise exception 'Ukjent spilltype'; end if;
  if (select count(*) from rooms where host = auth.uid() and expires_at > now()) >= 3 then raise exception 'Du har allerede tre åpne rom'; end if;
  loop
    new_code := (select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::int, 1), '') from generate_series(1, 6));
    begin
      insert into rooms (name, code, host, seed, kind, expires_at)
        values (trim(room_name), new_code, auth.uid(), floor(random() * 2000000000)::int, room_kind,
          now() + (case when room_kind = 'flukt' then interval '15 minutes' else interval '1 hour' end))
        returning * into r;
      exit;
    exception when unique_violation then
      tries := tries + 1; if tries > 5 then raise; end if;
    end;
  end loop;
  insert into room_players (room_id, user_id) values (r.id, auth.uid());
  return r;
end $$;

revoke execute on function public.create_room(text, text) from public, anon;
grant execute on function public.create_room(text, text) to authenticated;
