-- Femkamp, oppdatering 2: klaner med maks 8 og én klan per bruker, pluss rom.
-- Et rom med vanlig quiz er åpent i én time. Et rom med Flukten er åpent i 15 minutter.
-- Lim hele teksten inn i en NY spørring i Supabase > SQL Editor og trykk Run.

create or replace function public.create_clan(clan_name text) returns public.clans
language plpgsql security definer set search_path = public as $$
declare c public.clans; new_code text; tries int := 0;
begin
  if auth.uid() is null then raise exception 'Du må være logget inn'; end if;
  if exists (select 1 from clan_members where user_id = auth.uid()) then raise exception 'Du er allerede med i en klan'; end if;
  loop
    new_code := (select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::int, 1), '') from generate_series(1, 6));
    begin
      insert into clans (name, code, owner) values (trim(clan_name), new_code, auth.uid()) returning * into c;
      exit;
    exception when unique_violation then
      tries := tries + 1; if tries > 5 then raise; end if;
    end;
  end loop;
  insert into clan_members (clan_id, user_id) values (c.id, auth.uid());
  return c;
end $$;

create or replace function public.join_clan(clan_code text) returns public.clans
language plpgsql security definer set search_path = public as $$
declare c public.clans;
begin
  if auth.uid() is null then raise exception 'Du må være logget inn'; end if;
  select * into c from clans where code = upper(trim(clan_code));
  if not found then raise exception 'Fant ingen klan med den koden'; end if;
  if exists (select 1 from clan_members where clan_id = c.id and user_id = auth.uid()) then return c; end if;
  if exists (select 1 from clan_members where user_id = auth.uid()) then raise exception 'Du er allerede med i en klan'; end if;
  if (select count(*) from clan_members where clan_id = c.id) >= 8 then raise exception 'Klanen er full. Det er plass til åtte.'; end if;
  insert into clan_members (clan_id, user_id) values (c.id, auth.uid());
  return c;
end $$;

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 24),
  code text not null unique,
  host uuid not null references public.profiles(id) on delete cascade,
  seed int not null,
  kind text not null default 'quiz' check (kind in ('quiz', 'flukt')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '1 hour'
);

create table public.room_players (
  room_id uuid not null references public.rooms(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

create table public.room_scores (
  room_id uuid not null references public.rooms(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  score int not null check (score between 0 and 100000),
  max int not null check (max between 1 and 100000),
  created_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

alter table public.rooms enable row level security;
alter table public.room_players enable row level security;
alter table public.room_scores enable row level security;

create function public.in_room(r uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from room_players where room_id = r and user_id = auth.uid());
$$;

-- Bare de som er med i rommet ser rommet, spillerne og poengene.
create policy rooms_read on public.rooms for select to authenticated using (public.in_room(id));
create policy room_players_read on public.room_players for select to authenticated using (public.in_room(room_id));
create policy room_scores_read on public.room_scores for select to authenticated using (public.in_room(room_id));
-- Poeng kan leveres mens rommet er åpent, pluss litt ekstra tid for dem som startet i siste liten. Første forsøk teller.
create policy room_scores_insert on public.room_scores for insert to authenticated
  with check (user_id = auth.uid() and public.in_room(room_id)
    and exists (select 1 from public.rooms where id = room_id
      and now() < expires_at + (case when kind = 'flukt' then interval '10 minutes' else interval '20 minutes' end)));

create function public.create_room(room_name text, room_kind text default 'quiz') returns public.rooms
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

create function public.join_room(room_code text) returns public.rooms
language plpgsql security definer set search_path = public as $$
declare r public.rooms;
begin
  if auth.uid() is null then raise exception 'Du må være logget inn'; end if;
  select * into r from rooms where code = upper(trim(room_code));
  if not found then raise exception 'Fant ikke noe rom med den koden'; end if;
  if exists (select 1 from room_players where room_id = r.id and user_id = auth.uid()) then return r; end if;
  if now() > r.expires_at then raise exception 'Rommet er stengt'; end if;
  if (select count(*) from room_players where room_id = r.id) >= 30 then raise exception 'Rommet er fullt'; end if;
  insert into room_players (room_id, user_id) values (r.id, auth.uid());
  return r;
end $$;

revoke execute on function public.create_room(text, text), public.join_room(text), public.in_room(uuid) from public, anon;
grant execute on function public.create_room(text, text), public.join_room(text), public.in_room(uuid) to authenticated;
grant select on public.rooms to authenticated;
grant select on public.room_players to authenticated;
grant select, insert on public.room_scores to authenticated;
