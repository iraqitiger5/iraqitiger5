-- v12: جدول مصاريف الشركة
create table if not exists public.expenses (
  id bigint generated always as identity primary key,
  spent_on date not null default current_date,
  note text not null default '',
  by_who text not null check (by_who in ('ahmet','hasan')),
  amount numeric not null default 0,
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid()
);
alter table public.expenses enable row level security;
create policy expenses_admin on public.expenses for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy expenses_scanner_read on public.expenses for select to authenticated using (public.is_scanner());
revoke all on public.expenses from anon;
grant select, insert, update, delete on public.expenses to authenticated;

-- v13: صورة مرفقة بالمصروف
alter table public.expenses add column if not exists image text;
alter table public.expenses add column if not exists has_image boolean generated always as (image is not null and image <> '') stored;
