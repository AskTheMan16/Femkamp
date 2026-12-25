-- Femkamp: kontoer, klaner og poeng. Lim hele fila inn i Supabase > SQL Editor og trykk Run.
-- Innlogging (e-post og passord) håndteres av Supabase Auth. Passord lagres aldri i disse tabellene.

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null check (username ~ '^[A-Za-z0-9_æøåÆØÅ]{3,16}$'),
  tag int not null check (tag between 1000 and 9999),
  created_at timestamptz not null default now(),
  unique (username, tag)
);

create table public.clans (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 24),
  code text not null unique,
  owner uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.clan_members (
  clan_id uuid not null references public.clans(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (clan_id, user_id)
);

create table public.scores (
  user_id uuid not null references public.profiles(id) on delete cascade,
  quiz_id text not null check (char_length(quiz_id) between 1 and 60),
  score int not null check (score between 0 and 1000),
  max int not null check (max between 1 and 1000),
  created_at timestamptz not null default now(),
  primary key (user_id, quiz_id)
);

alter table public.profiles enable row level security;
alter table public.clans enable row level security;
alter table public.clan_members enable row level security;
alter table public.scores enable row level security;

-- Hjelpefunksjoner som policyene bruker. De kjører med eierens rettigheter for å unngå at policyene kaller seg selv.
create function public.is_member(c uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from clan_members where clan_id = c and user_id = auth.uid());
$$;

create function public.shares_clan(u uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (
    select 1 from clan_members a join clan_members b on a.clan_id = b.clan_id
    where a.user_id = auth.uid() and b.user_id = u);
$$;

-- Profiler: alle innloggede kan se brukernavn og tall, men bare endre sin egen.
create policy profiles_read on public.profiles for select to authenticated using (true);
create policy profiles_insert on public.profiles for insert to authenticated with check (id = auth.uid());
create policy profiles_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- Klaner og medlemmer: bare medlemmer ser klanen. Du kan melde deg ut selv.
create policy clans_read on public.clans for select to authenticated using (public.is_member(id));
create policy members_read on public.clan_members for select to authenticated using (public.is_member(clan_id));
create policy members_leave on public.clan_members for delete to authenticated using (user_id = auth.uid());

-- Poeng: du ser dine egne og klanvennenes. Første forsøk teller, så poeng kan ikke endres eller slettes.
create policy scores_read on public.scores for select to authenticated using (user_id = auth.uid() or public.shares_clan(user_id));
create policy scores_insert on public.scores for insert to authenticated with check (user_id = auth.uid());

-- Opprett klan: lager en invitasjonskode på seks tegn og melder deg inn.
create function public.create_clan(clan_name text) returns public.clans
language plpgsql security definer set search_path = public as $$
declare c public.clans; new_code text; tries int := 0;
begin
  if auth.uid() is null then raise exception 'Du må være logget inn'; end if;
  if (select count(*) from clan_members where user_id = auth.uid()) >= 10 then raise exception 'Du kan være med i høyst 10 klaner'; end if;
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

-- Bli med i klan med kode.
create function public.join_clan(clan_code text) returns public.clans
language plpgsql security definer set search_path = public as $$
declare c public.clans;
begin
  if auth.uid() is null then raise exception 'Du må være logget inn'; end if;
  select * into c from clans where code = upper(trim(clan_code));
  if not found then raise exception 'Fant ingen klan med den koden'; end if;
  if (select count(*) from clan_members where clan_id = c.id) >= 50 then raise exception 'Klanen er full'; end if;
  if (select count(*) from clan_members where user_id = auth.uid()) >= 10 then raise exception 'Du kan være med i høyst 10 klaner'; end if;
  insert into clan_members (clan_id, user_id) values (c.id, auth.uid()) on conflict do nothing;
  return c;
end $$;

revoke execute on function public.create_clan(text), public.join_clan(text), public.is_member(uuid), public.shares_clan(uuid) from public, anon;
grant execute on function public.create_clan(text), public.join_clan(text), public.is_member(uuid), public.shares_clan(uuid) to authenticated;

-- Tilgang for innloggede brukere. Radreglene over bestemmer hvilke rader hver enkelt får se og endre.
grant select, insert, update on public.profiles to authenticated;
grant select on public.clans to authenticated;
grant select, delete on public.clan_members to authenticated;
grant select, insert on public.scores to authenticated;
