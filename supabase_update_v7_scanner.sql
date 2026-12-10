-- v7: صلاحية "موظف مسح" (scanner): مسح الطلبات وفتح/إغلاق الشحنات فقط
alter table public.staff drop constraint if exists staff_role_check;
alter table public.staff add constraint staff_role_check check (role = any (array['admin','staff','scanner']));

create or replace function public.is_scanner() returns boolean language sql stable security definer set search_path=public as
$$ select exists(select 1 from staff where user_id=auth.uid() and role='scanner') $$;

drop policy if exists orders_scanner_read on public.orders;
create policy orders_scanner_read on public.orders for select to authenticated using (public.is_scanner());
drop policy if exists settings_scanner_read on public.settings;
create policy settings_scanner_read on public.settings for select to authenticated using (public.is_scanner());

-- NOTE: دوال scanner_update_order و scanner_set_shipments مطبّقة على قاعدة البيانات (migration v7_scanner_role).
-- لإعطاء الصلاحية لحساب:  update staff set role='scanner' where user_id='<UID>';

-- v8: موظف المسح يرى كل الصفحات (قراءة فقط)
create policy customers_scanner_read on public.customers for select to authenticated using (public.is_scanner());
create policy requests_scanner_read on public.requests for select to authenticated using (public.is_scanner());
create policy audit_scanner_read on public.audit_log for select to authenticated using (public.is_scanner());

-- v9: موظف المسح يستطيع إنشاء طلب «شحن فقط» جديد فقط (بدون تعديل أو حذف)
create policy orders_scanner_insert_shiponly on public.orders for insert to authenticated
  with check (public.is_scanner() and (data->>'shipOnly')='true' and status='تم الشراء');

-- v10: موظف المسح يعدّل طلبات «شحن فقط» (ما دامت بحالة تم الشراء)
create policy orders_scanner_update_shiponly on public.orders for update to authenticated
  using (public.is_scanner() and (data->>'shipOnly')='true' and status='تم الشراء')
  with check (public.is_scanner() and (data->>'shipOnly')='true' and status='تم الشراء');

-- v11: دور manager (مدير مساعد): كل صلاحيات المدير عدا صفحتي الحسابات وسجل المدراء
-- (الجداول: policies باسم *_manager، والدالة is_manager()، وتحديث bump_order_sequence / scanner_set_shipments)
-- لتعيينه:  update staff set role='manager' where user_id='<UID>';
