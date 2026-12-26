-- ============================================================
-- G-UP | XCOM import integrity fix
-- Migration: v1.2.1
-- Apply AFTER gup_xcom_pipeline_v1_2.sql
--
-- Fixes: retry state corruption, duplicate accounting, and rows
-- silently left without a target record. Scientific values are not
-- modified by this migration.
-- ============================================================

begin;

create or replace function public.gup_import_xcom_batch(p_batch_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_batch public.xcom_import_batches%rowtype;
  v_received integer := 0;
  v_inserted integer := 0;
  v_duplicates integer := 0;
  v_rejected integer := 0;
  v_import_id bigint;
begin
  select * into v_batch
  from public.xcom_import_batches
  where batch_id = p_batch_id
  for update;

  if not found then
    raise exception 'Unknown XCOM batch: %', p_batch_id;
  end if;

  if v_batch.batch_status not in ('validated') then
    raise exception 'Only a validated batch can be imported. Current status: %', v_batch.batch_status;
  end if;

  if not exists (
    select 1 from public.data_sources ds
    where ds.source_id = v_batch.source_id
  ) then
    raise exception 'The batch source does not exist.';
  end if;

  if length(trim(coalesce(v_batch.source_version, ''))) = 0 then
    raise exception 'A non-empty source version is required.';
  end if;

  select count(*) into v_received
  from public.xcom_staging
  where batch_id = p_batch_id;

  -- Insert new rows and link only rows actually inserted by this statement.
  with inserted as (
    insert into public.photon_data (
      element_id, photon_energy_keV,
      mass_attenuation_cm2_g,
      mass_attenuation_without_coherent_cm2_g,
      photoelectric_cm2_g, incoherent_cm2_g, coherent_cm2_g,
      pair_nuclear_cm2_g, pair_electron_cm2_g,
      source_id, dataset_version, data_status,
      verification_notes, created_at
    )
    select
      e.element_id,
      case when v_batch.energy_unit = 'MeV' then s.photon_energy * 1000
           else s.photon_energy end,
      s.total_with_coherent,
      s.total_without_coherent,
      s.photoelectric, s.incoherent, s.coherent,
      s.pair_nuclear, s.pair_electron,
      v_batch.source_id,
      v_batch.source_version,
      'unverified',
      'Imported through G-UP XCOM staging. Source verification required.',
      now()
    from public.xcom_staging s
    join public.elements e on upper(e.symbol) = upper(trim(s.element_symbol))
    where s.batch_id = p_batch_id
      and s.validation_status = 'ready'
    on conflict do nothing
    returning photon_data_id, element_id, photon_energy_keV
  )
  update public.xcom_staging s
  set validation_status = 'imported',
      imported_photon_data_id = i.photon_data_id,
      validation_message = 'New target row inserted as unverified.'
  from public.elements e
  join inserted i on i.element_id = e.element_id
  where s.batch_id = p_batch_id
    and s.validation_status = 'ready'
    and upper(e.symbol) = upper(trim(s.element_symbol))
    and i.photon_energy_keV = case
      when v_batch.energy_unit = 'MeV' then s.photon_energy * 1000
      else s.photon_energy end;

  get diagnostics v_inserted = row_count;

  -- Rows that already existed before this import are duplicates, not inserts.
  update public.xcom_staging s
  set validation_status = 'duplicate',
      imported_photon_data_id = p.photon_data_id,
      validation_message = 'Matching source/version/energy row already existed; no new row inserted.'
  from public.elements e
  join public.photon_data p
    on p.element_id = e.element_id
   and p.source_id = v_batch.source_id
   and p.dataset_version = v_batch.source_version
  where s.batch_id = p_batch_id
    and s.validation_status = 'ready'
    and upper(e.symbol) = upper(trim(s.element_symbol))
    and p.photon_energy_keV = case
      when v_batch.energy_unit = 'MeV' then s.photon_energy * 1000
      else s.photon_energy end;

  get diagnostics v_duplicates = row_count;

  -- Any remaining ready row could not be mapped to a target record.
  update public.xcom_staging
  set validation_status = 'rejected',
      validation_message = 'Import failed: no matching target photon_data row was created or found.'
  where batch_id = p_batch_id
    and validation_status = 'ready';

  select count(*) into v_rejected
  from public.xcom_staging
  where batch_id = p_batch_id
    and validation_status = 'rejected';

  insert into public.photon_import_log
    (source_id, source_file_name, dataset_version,
     records_received, records_inserted, records_rejected,
     import_status, details)
  values
    (v_batch.source_id, v_batch.source_file_name, v_batch.source_version,
     v_received, v_inserted, v_rejected,
     case when v_inserted + v_duplicates > 0 then 'completed' else 'failed' end,
     jsonb_build_object(
       'batch_id', p_batch_id,
       'records_duplicate', v_duplicates,
       'energy_unit', v_batch.energy_unit,
       'data_status', 'unverified',
       'note', 'Duplicate rows are not counted as newly inserted records.'
     ))
  returning import_id into v_import_id;

  update public.xcom_import_batches
  set records_received = v_received,
      records_inserted = v_inserted,
      records_duplicate = v_duplicates,
      records_rejected = v_rejected,
      batch_status = case
        when v_inserted + v_duplicates = 0 then 'failed'
        when v_rejected > 0 then 'partially_imported'
        else 'imported'
      end,
      completed_at = now()
  where batch_id = p_batch_id;

  return jsonb_build_object(
    'batch_id', p_batch_id,
    'records_received', v_received,
    'records_inserted', v_inserted,
    'records_duplicate', v_duplicates,
    'records_rejected', v_rejected,
    'import_log_id', v_import_id,
    'data_status', 'unverified'
  );
end;
$$;

revoke all on function public.gup_import_xcom_batch(uuid) from public, anon, authenticated;

insert into public.database_versions(version_number, description)
values ('1.2.1', 'XCOM import integrity: accurate insert/duplicate/rejection accounting and safe batch state transitions')
on conflict (version_number) do nothing;

commit;

-- Verification
select version_number, description
from public.database_versions
where version_number = '1.2.1';

select routine_name, security_type
from information_schema.routines
where routine_schema = 'public'
  and routine_name = 'gup_import_xcom_batch';
