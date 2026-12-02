create table if not exists public.community_levels (
	id uuid primary key default gen_random_uuid(),
	owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
	title text not null check (char_length(btrim(title)) between 1 and 80),
	artist text not null default '' check (char_length(artist) <= 100),
	creator_name text not null check (char_length(btrim(creator_name)) between 1 and 40),
	chart_path text not null unique
		check (chart_path ~ '^[0-9a-fA-F-]{36}/[0-9a-f]{32}\.json$'),
	note_count integer not null check (note_count between 1 and 10000),
	bpm double precision check (bpm is null or bpm between 1 and 400),
	status text not null default 'pending' check (status in ('pending', 'published', 'rejected')),
	created_at timestamptz not null default now()
);

alter table public.community_levels enable row level security;

grant select on public.community_levels to anon, authenticated;
grant insert on public.community_levels to authenticated;

drop policy if exists "Published or own community charts are readable" on public.community_levels;
create policy "Published or own community charts are readable"
on public.community_levels
for select
to anon, authenticated
using (status = 'published' or owner_id = (select auth.uid()));

drop policy if exists "Users can submit pending community charts" on public.community_levels;
create policy "Users can submit pending community charts"
on public.community_levels
for insert
to authenticated
with check (
	owner_id = (select auth.uid())
	and status = 'pending'
	and created_at between now() - interval '1 minute' and now() + interval '1 minute'
	and split_part(chart_path, '/', 1) = (select auth.uid()::text)
);

create or replace function public.limit_community_chart_submissions()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
	recent_submissions integer;
begin
	if new.owner_id is distinct from auth.uid() then
		raise exception 'Community chart owner does not match the signed-in user.';
	end if;
	perform pg_advisory_xact_lock(hashtextextended(new.owner_id::text, 0));
	select count(*) into recent_submissions
	from public.community_levels
	where owner_id = auth.uid()
		and created_at > now() - interval '24 hours';
	if recent_submissions >= 5 then
		raise exception 'You can submit up to 5 charts per 24 hours.';
	end if;
	return new;
end;
$$;

revoke all on function public.limit_community_chart_submissions() from public, anon, authenticated;

drop trigger if exists limit_community_chart_submissions on public.community_levels;
create trigger limit_community_chart_submissions
before insert on public.community_levels
for each row execute function public.limit_community_chart_submissions();

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('community-charts', 'community-charts', false, 2097152, array['application/json'])
on conflict (id) do update
set public = false,
	file_size_limit = 2097152,
	allowed_mime_types = array['application/json'];

drop policy if exists "Users can upload their own community charts" on storage.objects;
create policy "Users can upload their own community charts"
on storage.objects
for insert
to authenticated
with check (
	bucket_id = 'community-charts'
	and (storage.foldername(name))[1] = (select auth.uid()::text)
	and (
		select count(*)
		from storage.objects existing
		where existing.bucket_id = 'community-charts'
			and (storage.foldername(existing.name))[1] = (select auth.uid()::text)
	) < 20
);

drop policy if exists "Published or own community chart files are readable" on storage.objects;
create policy "Published or own community chart files are readable"
on storage.objects
for select
to anon, authenticated
using (
	bucket_id = 'community-charts'
	and (
		(storage.foldername(name))[1] = (select auth.uid()::text)
		or exists (
			select 1
			from public.community_levels level
			where level.chart_path = storage.objects.name
				and level.status = 'published'
		)
	)
);

drop policy if exists "Owners can remove unlisted community chart files" on storage.objects;
create policy "Owners can remove unlisted community chart files"
on storage.objects
for delete
to authenticated
using (
	bucket_id = 'community-charts'
	and (storage.foldername(name))[1] = (select auth.uid()::text)
	and not exists (
		select 1
		from public.community_levels level
		where level.chart_path = storage.objects.name
	)
);
