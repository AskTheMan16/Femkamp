-- Femkamp, oppdatering 4: alle må være klare før en runde starter, flere runder i samme rom,
-- og rom med Flukten er åpne i 30 minutter i stedet for 15.
-- Den tåler å bli kjørt flere ganger.
-- Lim hele teksten inn i en NY, tom spørring i Supabase > SQL Editor og trykk Run.

alter table public.rooms add column if not exists round int not null default 0;
alter table public.rooms add column if not exists round_at timestamptz;
alter table public.room_players add column if not exists ready boolean not null default false;
alter table public.room_players add column if not exists seen_at timestamptz not null default now();

-- Poeng lagres per runde. Første forsøk i hver runde teller.
alter table public.room_scores add column if not exists round int not null default 1;
alter table public.room_scores drop constraint if exists room_scores_pkey;
alter table public.room_scores add primary key (room_id, user_id, round);

drop policy if exists room_scores_insert on public.room_scores;
create policy room_scores_insert on public.room_scores for insert to authenticated
  with check (user_id = auth.uid() and public.in_room(room_id)
    and exists (select 1 from public.rooms where rooms.id = room_scores.room_id
      and room_scores.round between 1 and greatest(rooms.round, 1)
      and now() < rooms.expires_at + (case when rooms.kind = 'flukt' then interval '10 minutes' else interval '20 minutes' end)));

-- Forteller rommet at du er her, setter deg klar eller ikke klar, og starter neste runde når alle som er til stede er klare.
create or replace function public.room_sync(r uuid, set_ready boolean default null) returns json
language plpgsql security definer set search_path = public as $$
declare rm public.rooms; n_active int; n_ready int;
begin
  if auth.uid() is null then raise exception 'Du må være logget inn'; end if;
  if not exists (select 1 from room_players where room_id = r and user_id = auth.uid()) then raise exception 'Du er ikke med i rommet'; end if;
  select * into rm from rooms where id = r for update;
  update room_players set seen_at = now(),
    ready = case when now() < rm.expires_at then coalesce(set_ready, ready) else false end
    where room_id = r and user_id = auth.uid();
  if now() < rm.expires_at then
    select count(*), count(*) filter (where ready) into n_active, n_ready
      from room_players where room_id = r and seen_at > now() - interval '25 seconds';
    if n_active > 0 and n_ready = n_active then
      update rooms set round = round + 1, round_at = now() where id = r returning * into rm;
      update room_players set ready = false where room_id = r;
    end if;
  end if;
  return json_build_object('round', rm.round, 'round_at', rm.round_at, 'expires_at', rm.expires_at,
    'players', (select coalesce(json_agg(json_build_object('user_id', p.user_id, 'ready', p.ready,
      'active', p.seen_at > now() - interval '25 seconds')), '[]'::json) from room_players p where p.room_id = r));
end $$;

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
          now() + (case when room_kind = 'flukt' then interval '30 minutes' else interval '1 hour' end))
        returning * into r;
      exit;
    exception when unique_violation then
      tries := tries + 1; if tries > 5 then raise; end if;
    end;
  end loop;
  insert into room_players (room_id, user_id) values (r.id, auth.uid());
  return r;
end $$;

revoke execute on function public.room_sync(uuid, boolean), public.create_room(text, text) from public, anon;
grant execute on function public.room_sync(uuid, boolean), public.create_room(text, text) to authenticated;
notify pgrst, 'reload schema';
