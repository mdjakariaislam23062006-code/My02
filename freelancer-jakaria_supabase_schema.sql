create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  role text not null default 'client' check (role in ('client', 'admin')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.clients (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  full_name text not null default '',
  email text not null,
  whatsapp text,
  business_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique default ('FJ-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10))),
  client_id uuid not null references public.clients(id) on delete restrict,
  business_name text not null,
  service text not null,
  description text not null,
  budget text,
  expected_delivery text,
  reference_url text,
  requirements text,
  whatsapp text,
  status text not null default 'New' check (status in ('New', 'Under Review', 'Accepted', 'In Progress', 'Submitted', 'Revision Requested', 'Completed', 'Cancelled')),
  progress integer not null default 0 check (progress between 0 and 100),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.order_updates (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  author_role text not null check (author_role in ('client', 'admin')),
  message text not null check (char_length(message) between 1 and 3000),
  created_at timestamptz not null default now()
);

create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  order_id uuid unique references public.orders(id) on delete set null,
  client_id uuid references public.clients(id) on delete set null,
  title text not null,
  description text not null default '',
  status text not null default 'Planning',
  progress integer not null default 0 check (progress between 0 and 100),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.portfolio (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  client_name text,
  industry text,
  category text not null default 'Strategy',
  summary text not null default '',
  challenge text not null default '',
  strategy text not null default '',
  execution text not null default '',
  results text not null default '',
  cover_image text,
  gallery text[] not null default '{}',
  published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.testimonials (
  id uuid primary key default gen_random_uuid(),
  client_name text not null,
  client_title text,
  quote text not null,
  published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  client_id uuid not null references public.clients(id) on delete cascade,
  rating integer not null check (rating between 1 and 5),
  review_text text not null check (char_length(review_text) between 5 and 2000),
  published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  amount numeric(12, 2),
  currency text not null default 'USD',
  status text not null default 'Unpaid' check (status in ('Unpaid', 'Partially paid', 'Paid', 'Refunded')),
  updated_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  order_id uuid references public.orders(id) on delete cascade,
  title text not null,
  body text not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.deliverables (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  filename text not null,
  storage_path text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.reference_files (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  filename text not null,
  storage_path text not null unique,
  created_at timestamptz not null default now()
);

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
$$;

create or replace function public.owns_order(target_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.orders o
    join public.clients c on c.id = o.client_id
    where o.id = target_order_id and c.user_id = (select auth.uid())
  );
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  person_name text := coalesce(new.raw_user_meta_data ->> 'full_name', '');
begin
  insert into public.profiles (id, full_name)
  values (new.id, person_name)
  on conflict (id) do update set full_name = excluded.full_name, updated_at = now();

  insert into public.clients (user_id, full_name, email)
  values (new.id, person_name, lower(new.email))
  on conflict (user_id) do update set email = lower(excluded.email), full_name = excluded.full_name, updated_at = now();
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert or update of email, raw_user_meta_data on auth.users
  for each row execute function public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.clients enable row level security;
alter table public.orders enable row level security;
alter table public.order_updates enable row level security;
alter table public.projects enable row level security;
alter table public.portfolio enable row level security;
alter table public.testimonials enable row level security;
alter table public.reviews enable row level security;
alter table public.payments enable row level security;
alter table public.notifications enable row level security;
alter table public.deliverables enable row level security;
alter table public.reference_files enable row level security;

drop policy if exists "profiles read own or admin" on public.profiles;
create policy "profiles read own or admin" on public.profiles for select to authenticated
using ((select auth.uid()) = id or (select public.is_admin()));
drop policy if exists "profiles update own" on public.profiles;
create policy "profiles update own" on public.profiles for update to authenticated
using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
revoke update on public.profiles from authenticated;
grant update (full_name) on public.profiles to authenticated;

drop policy if exists "clients read own or admin" on public.clients;
create policy "clients read own or admin" on public.clients for select to authenticated
using (user_id = (select auth.uid()) or (select public.is_admin()));
drop policy if exists "clients update own" on public.clients;
create policy "clients update own" on public.clients for update to authenticated
using (user_id = (select auth.uid()) or (select public.is_admin()))
with check (user_id = (select auth.uid()) or (select public.is_admin()));
revoke insert, delete on public.clients from authenticated;

drop policy if exists "orders read own or admin" on public.orders;
create policy "orders read own or admin" on public.orders for select to authenticated
using ((select public.is_admin()) or exists (
  select 1 from public.clients c where c.id = orders.client_id and c.user_id = (select auth.uid())
));
drop policy if exists "clients create own orders" on public.orders;
create policy "clients create own orders" on public.orders for insert to authenticated
with check (
  status = 'New' and progress = 0
  and exists (select 1 from public.clients c where c.id = orders.client_id and c.user_id = (select auth.uid()))
);
drop policy if exists "admin update orders" on public.orders;
create policy "admin update orders" on public.orders for update to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));
drop policy if exists "admin delete orders" on public.orders;
create policy "admin delete orders" on public.orders for delete to authenticated
using ((select public.is_admin()));

drop policy if exists "updates read own or admin" on public.order_updates;
create policy "updates read own or admin" on public.order_updates for select to authenticated
using ((select public.is_admin()) or (select public.owns_order(order_id)));
drop policy if exists "order participants add updates" on public.order_updates;
create policy "order participants add updates" on public.order_updates for insert to authenticated
with check (
  ((author_role = 'admin') and (select public.is_admin()))
  or ((author_role = 'client') and (select public.owns_order(order_id)))
);
drop policy if exists "admin manage updates" on public.order_updates;
create policy "admin manage updates" on public.order_updates for delete to authenticated
using ((select public.is_admin()));

drop policy if exists "projects read own or admin" on public.projects;
create policy "projects read own or admin" on public.projects for select to authenticated
using ((select public.is_admin()) or exists (
  select 1 from public.clients c where c.id = projects.client_id and c.user_id = (select auth.uid())
));
drop policy if exists "admin manage projects" on public.projects;
create policy "admin manage projects" on public.projects for all to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));

drop policy if exists "published portfolio is public" on public.portfolio;
create policy "published portfolio is public" on public.portfolio for select to anon, authenticated
using (published or (select public.is_admin()));
drop policy if exists "admin manage portfolio" on public.portfolio;
create policy "admin manage portfolio" on public.portfolio for all to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));

drop policy if exists "published testimonials are public" on public.testimonials;
create policy "published testimonials are public" on public.testimonials for select to anon, authenticated
using (published or (select public.is_admin()));
drop policy if exists "admin manage testimonials" on public.testimonials;
create policy "admin manage testimonials" on public.testimonials for all to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));

drop policy if exists "reviews read own or published or admin" on public.reviews;
create policy "reviews read own or published or admin" on public.reviews for select to anon, authenticated
using (
  published
  or (select public.is_admin())
  or exists (select 1 from public.clients c where c.id = reviews.client_id and c.user_id = (select auth.uid()))
);
drop policy if exists "clients review completed own order" on public.reviews;
create policy "clients review completed own order" on public.reviews for insert to authenticated
with check (
  not published
  and exists (
    select 1 from public.orders o
    join public.clients c on c.id = o.client_id
    where o.id = reviews.order_id and o.status = 'Completed'
      and c.id = reviews.client_id and c.user_id = (select auth.uid())
  )
);
drop policy if exists "admin manage reviews" on public.reviews;
create policy "admin manage reviews" on public.reviews for update to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));

drop policy if exists "payments read own or admin" on public.payments;
create policy "payments read own or admin" on public.payments for select to authenticated
using ((select public.is_admin()) or (select public.owns_order(order_id)));
drop policy if exists "admin manage payments" on public.payments;
create policy "admin manage payments" on public.payments for all to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));

drop policy if exists "notifications read own or admin" on public.notifications;
create policy "notifications read own or admin" on public.notifications for select to authenticated
using (user_id = (select auth.uid()) or (select public.is_admin()));
drop policy if exists "admin manage notifications" on public.notifications;
create policy "admin manage notifications" on public.notifications for all to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));

drop policy if exists "deliverables read own or admin" on public.deliverables;
create policy "deliverables read own or admin" on public.deliverables for select to authenticated
using ((select public.is_admin()) or (select public.owns_order(order_id)));
drop policy if exists "admin manage deliverables" on public.deliverables;
create policy "admin manage deliverables" on public.deliverables for all to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));

drop policy if exists "reference files read own or admin" on public.reference_files;
create policy "reference files read own or admin" on public.reference_files for select to authenticated
using ((select public.is_admin()) or (select public.owns_order(order_id)));
drop policy if exists "client attaches references to own order" on public.reference_files;
create policy "client attaches references to own order" on public.reference_files for insert to authenticated
with check ((select public.owns_order(order_id)));
drop policy if exists "admin manages reference file records" on public.reference_files;
create policy "admin manages reference file records" on public.reference_files for delete to authenticated
using ((select public.is_admin()));

grant select on public.profiles, public.clients, public.orders, public.order_updates, public.projects, public.portfolio, public.testimonials, public.reviews, public.payments, public.notifications, public.deliverables, public.reference_files to authenticated;
grant select on public.portfolio, public.testimonials, public.reviews to anon;
grant insert, update, delete on public.orders, public.order_updates, public.projects, public.portfolio, public.testimonials, public.reviews, public.payments, public.notifications, public.deliverables, public.reference_files to authenticated;
grant insert on public.orders, public.order_updates to authenticated;
grant usage, select on all sequences in schema public to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('deliverables', 'deliverables', false, 20971520, array['application/pdf', 'image/jpeg', 'image/png', 'image/webp', 'application/zip', 'text/plain'])
on conflict (id) do update set public = false, file_size_limit = 20971520;
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('client-references', 'client-references', false, 20971520, array['application/pdf', 'image/jpeg', 'image/png', 'image/webp', 'application/zip', 'text/plain'])
on conflict (id) do update set public = false, file_size_limit = 20971520;

drop policy if exists "deliverables files read own or admin" on storage.objects;
create policy "deliverables files read own or admin" on storage.objects for select to authenticated
using (
  bucket_id = 'deliverables'
  and (
    (select public.is_admin())
    or (select public.owns_order(((storage.foldername(name))[1])::uuid))
  )
);
drop policy if exists "admin uploads deliverables" on storage.objects;
create policy "admin uploads deliverables" on storage.objects for insert to authenticated
with check (bucket_id = 'deliverables' and (select public.is_admin()));
drop policy if exists "admin removes deliverables" on storage.objects;
create policy "admin removes deliverables" on storage.objects for delete to authenticated
using (bucket_id = 'deliverables' and (select public.is_admin()));

drop policy if exists "reference files read own or admin" on storage.objects;
create policy "reference files read own or admin" on storage.objects for select to authenticated
using (
  bucket_id = 'client-references'
  and (
    (select public.is_admin())
    or (select public.owns_order(((storage.foldername(name))[1])::uuid))
  )
);
drop policy if exists "clients upload references for own order" on storage.objects;
create policy "clients upload references for own order" on storage.objects for insert to authenticated
with check (
  bucket_id = 'client-references'
  and (select public.owns_order(((storage.foldername(name))[1])::uuid))
);
drop policy if exists "admin removes reference files" on storage.objects;
create policy "admin removes reference files" on storage.objects for delete to authenticated
using (bucket_id = 'client-references' and (select public.is_admin()));

-- After verifying the owner account, promote it from the Supabase SQL editor:
-- update public.profiles set role = 'admin' where id = (
--   select id from auth.users where lower(email) = lower('mdjakariaislam23062006@gmail.com')
-- );
