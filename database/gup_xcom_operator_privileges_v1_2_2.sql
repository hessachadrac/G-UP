-- ============================================================
-- G-UP | XCOM operator execution privileges
-- Migration: v1.2.2
-- Apply AFTER gup_xcom_import_integrity_v1_2_1.sql
-- ============================================================

begin;

-- Keep the ingestion API unavailable to public and ordinary users.
-- Permit only Supabase's trusted service role to invoke the controlled
-- validation/import routines through a server-side process.
revoke all on function public.gup_validate_xcom_batch(uuid) from public, anon, authenticated;
revoke all on function public.gup_import_xcom_batch(uuid) from public, anon, authenticated;

grant execute on function public.gup_validate_xcom_batch(uuid) to service_role;
grant execute on function public.gup_import_xcom_batch(uuid) to service_role;

-- Staging data remains private; service_role can administer it.
grant select, insert, update, delete on public.xcom_import_batches to service_role;
grant select, insert, update, delete on public.xcom_staging to service_role;
grant usage, select on sequence public.xcom_staging_staging_id_seq to service_role;

insert into public.database_versions(version_number, description)
values ('1.2.2', 'Restrict XCOM ingestion routines to trusted service_role and grant staging administration')
on conflict (version_number) do nothing;

commit;

-- Verification
select grantee, routine_name, privilege_type
from information_schema.routine_privileges
where specific_schema = 'public'
  and routine_name in ('gup_validate_xcom_batch','gup_import_xcom_batch')
  and grantee in ('anon','authenticated','service_role')
order by routine_name, grantee;

select version_number, description
from public.database_versions
where version_number = '1.2.2';
