-- ============================================================
-- G-UP | XCOM controlled import pipeline
-- Migration: v1.2.0
-- Compatible with gup_supabase_install_v1_1.sql
--
-- This migration creates staging and controlled import functions.
-- It DOES NOT download or insert XCOM scientific records.
-- Raw records must be supplied from an authorized source export.
-- ============================================================

begin;

-- Register the canonical source once.
insert into public.data_sources
  (source_name, organization, publication_title, publication_year, url, notes)
select
  'NIST XCOM SRD 8',
  'National Institute of Standards and Technology',
  'XCOM: Photon Cross Sections Database',
  2010,
  'https://physics.nist.gov/PhysRefData/Xcom/html/xcom1.html',
  'Photon interaction data. Import records retain source and dataset version.'
where not exists (
  select 1 from public.data_sources
  where source_name = 'NIST XCOM SRD 8'
);

create table if not exists public.xcom_import_batches (
  batch_id uuid primary key default gen_random_uuid(),
  source_id uuid not null references public.data_sources(source_id),
  batch_name text not null,
  source_version text not null,
  energy_unit text not null check (energy_unit in ('keV','MeV')),
  source_file_name text,
  source_url text,
  batch_status text not null default 'pending'
    check (batch_status in ('pending','validated','imported','partially_imported','failed')),
  records_received integer not null default 0,
  records_valid integer not null default 0,
  records_rejected integer not null default 0,
  records_inserted integer not null default 0,
  records_duplicate integer not null default 0,
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  check (length(trim(batch_name)) > 0),
  check (length(trim(source_version)) > 0)
);

create table if not exists public.xcom_staging (
  staging_id bigint generated always as identity primary key,
  batch_id uuid not null references public.xcom_import_batches(batch_id) on delete cascade,
  element_symbol varchar(3) not null,
  photon_energy numeric(24,12) not null check (photon_energy > 0),
  total_with_coherent numeric(24,14),
  total_without_coherent numeric(24,14),
  photoelectric numeric(24,14),
  incoherent numeric(24,14),
  coherent numeric(24,14),
  pair_nuclear numeric(24,14),
  pair_electron numeric(24,14),
  raw_record text,
  validation_status text not null default 'pending'
    check (validation_status in ('pending','ready','rejected','imported','duplicate')),
  validation_message text,
  imported_photon_data_id bigint references public.photon_data(photon_data_id),
  created_at timestamptz not null default now(),
  unique(batch_id, element_symbol, photon_energy)
);

create index if not exists idx_gup_xcom_staging_batch
  on public.xcom_staging(batch_id);
create index if not exists idx_gup_xcom_staging_status
  on public.xcom_staging(validation_status);
create index if not exists idx_gup_xcom_batch_status
  on public.xcom_import_batches(batch_status);

-- Validation view: only syntactic/structural checks, not independent
-- scientific verification of the source dataset.
create or replace view public.gup_xcom_staging_validation as
select
  s.staging_id,
  s.batch_id,
  upper(trim(s.element_symbol)) as element_symbol,
  s.photon_energy,
  b.energy_unit,
  case when b.energy_unit = 'MeV' then s.photon_energy * 1000
       else s.photon_energy end as photon_energy_keV,
  s.total_with_coherent,
  s.total_without_coherent,
  s.photoelectric,
  s.incoherent,
  s.coherent,
  s.pair_nuclear,
  s.pair_electron,
  case
    when e.element_id is null then 'UNKNOWN_ELEMENT'
    when s.total_with_coherent is null then 'MISSING_TOTAL'
    when s.photoelectric is null or s.incoherent is null
      or s.coherent is null or s.pair_nuclear is null
      or s.pair_electron is null then 'INCOMPLETE_COMPONENTS'
    when s.total_with_coherent < 0
      or coalesce(s.total_without_coherent,0) < 0
      or s.photoelectric < 0 or s.incoherent < 0
      or s.coherent < 0 or s.pair_nuclear < 0
      or s.pair_electron < 0 then 'NEGATIVE_COEFFICIENT'
    when s.total_without_coherent is not null
      and s.total_without_coherent > s.total_with_coherent
      then 'INCONSISTENT_TOTALS'
    when abs(
      s.total_with_coherent -
      (s.photoelectric + s.incoherent + s.coherent + s.pair_nuclear + s.pair_electron)
    ) > greatest(abs(s.total_with_coherent) * 0.02, 0.000000000001)
      then 'COMPONENT_SUM_REVIEW'
    else 'READY_FOR_REVIEW'
  end as validation_result
from public.xcom_staging s
join public.xcom_import_batches b on b.batch_id = s.batch_id
left join public.elements e on upper(e.symbol) = upper(trim(s.element_symbol));

-- Validate one batch. Rows with failed structural checks are rejected.
-- Component sum review remains rejected pending a human/source-definition review.
create or replace function public.gup_validate_xcom_batch(p_batch_id uuid)
returns jsonb
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_received integer;
  v_ready integer;
  v_rejected integer;
begin
  if not exists (select 1 from public.xcom_import_batches where batch_id = p_batch_id) then
    raise exception 'Unknown XCOM batch: %', p_batch_id;
  end if;

  update public.xcom_staging s
  set validation_status = case
        when v.validation_result = 'READY_FOR_REVIEW' then 'ready'
        else 'rejected'
      end,
      validation_message = v.validation_result
  from public.gup_xcom_staging_validation v
  where s.staging_id = v.staging_id
    and s.batch_id = p_batch_id
    and s.validation_status in ('pending','ready','rejected');

  select count(*) into v_received
  from public.xcom_staging where batch_id = p_batch_id;

  select count(*) into v_ready
  from public.xcom_staging where batch_id = p_batch_id and validation_status = 'ready';

  select count(*) into v_rejected
  from public.xcom_staging where batch_id = p_batch_id and validation_status = 'rejected';

  update public.xcom_import_batches
  set records_received = v_received,
      records_valid = v_ready,
      records_rejected = v_rejected,
      batch_status = case when v_received = 0 then 'failed'
                          when v_ready > 0 then 'validated'
                          else 'failed' end
  where batch_id = p_batch_id;

  return jsonb_build_object(
    'batch_id', p_batch_id,
    'records_received', v_received,
    'records_ready_for_review', v_ready,
    'records_rejected', v_rejected,
    'note', 'READY_FOR_REVIEW is structural validation only; scientific source verification is still required.'
  );
end;
$$;

-- Import only rows explicitly marked ready. They remain UNVERIFIED.
-- Duplicate rows are recorded as duplicates, never falsely marked imported.
create or replace function public.gup_import_xcom_batch(p_batch_id uuid)
returns jsonb
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_batch public.xcom_import_batches%rowtype;
  v_inserted integer := 0;
  v_duplicates integer := 0;
  v_import_id bigint;
begin
  select * into v_batch
  from public.xcom_import_batches
  where batch_id = p_batch_id
  for update;

  if not found then
    raise exception 'Unknown XCOM batch: %', p_batch_id;
  end if;

  if v_batch.source_id is null or v_batch.source_version is null
     or length(trim(v_batch.source_version)) = 0 then
    raise exception 'A source and non-empty source version are required.';
  end if;

  if v_batch.batch_status not in ('validated','partially_imported','imported') then
    raise exception 'Batch must be validated before import. Current status: %', v_batch.batch_status;
  end if;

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
  on conflict do nothing;

  get diagnostics v_inserted = row_count;

  -- Mark a staged row imported only when the corresponding target row exists
  -- for the same element, energy, source and dataset version.
  update public.xcom_staging s
  set validation_status = 'imported',
      imported_photon_data_id = p.photon_data_id,
      validation_message = 'Inserted into photon_data as unverified.'
  from public.elements e
  join public.photon_data p on p.element_id = e.element_id
  where s.batch_id = p_batch_id
    and s.validation_status = 'ready'
    and upper(e.symbol) = upper(trim(s.element_symbol))
    and p.photon_energy_keV = case
      when v_batch.energy_unit = 'MeV' then s.photon_energy * 1000
      else s.photon_energy end
    and p.source_id = v_batch.source_id
    and p.dataset_version = v_batch.source_version;

  get diagnostics v_duplicates = row_count;
  -- Count existing target matches as imported rows; determine inserted count
  -- separately from all staged rows successfully associated with target data.
  select count(*) into v_duplicates
  from public.xcom_staging
  where batch_id = p_batch_id and validation_status = 'imported';

  update public.xcom_staging s
  set validation_status = 'duplicate',
      validation_message = 'Matching source/version/energy record already existed; no new row inserted.'
  where s.batch_id = p_batch_id
    and s.validation_status = 'ready';

  insert into public.photon_import_log
    (source_id, source_file_name, dataset_version,
     records_received, records_inserted, records_rejected,
     import_status, details)
  values
    (v_batch.source_id, v_batch.source_file_name, v_batch.source_version,
     v_batch.records_received, v_inserted, v_batch.records_rejected,
     case when v_inserted > 0 then 'completed' else 'failed' end,
     jsonb_build_object(
       'batch_id', p_batch_id,
       'rows_linked_to_target', v_duplicates,
       'energy_unit', v_batch.energy_unit,
       'status_note', 'Imported rows remain unverified.'
     ))
  returning import_id into v_import_id;

  update public.xcom_import_batches
  set records_inserted = v_inserted,
      records_duplicate = greatest(v_duplicates - v_inserted, 0),
      batch_status = case
        when v_inserted > 0 and v_batch.records_rejected > 0 then 'partially_imported'
        when v_inserted > 0 then 'imported'
        else 'failed'
      end,
      completed_at = now()
  where batch_id = p_batch_id;

  return jsonb_build_object(
    'batch_id', p_batch_id,
    'records_inserted', v_inserted,
    'rows_linked_to_target', v_duplicates,
    'records_rejected', v_batch.records_rejected,
    'import_log_id', v_import_id,
    'data_status', 'unverified'
  );
end;
$$;

-- Keep staging and batch administration private to trusted database operators.
alter table public.xcom_import_batches enable row level security;
alter table public.xcom_staging enable row level security;
revoke all on public.xcom_import_batches from anon, authenticated;
revoke all on public.xcom_staging from anon, authenticated;
revoke all on function public.gup_validate_xcom_batch(uuid) from public, anon, authenticated;
revoke all on function public.gup_import_xcom_batch(uuid) from public, anon, authenticated;

insert into public.database_versions(version_number, description)
values ('1.2.0', 'Controlled XCOM staging, structural validation, and unverified import pipeline')
on conflict (version_number) do nothing;

commit;

-- Verification
select table_name
from information_schema.tables
where table_schema = 'public'
  and table_name in ('xcom_import_batches','xcom_staging')
order by table_name;

select routine_name
from information_schema.routines
where routine_schema = 'public'
  and routine_name in ('gup_validate_xcom_batch','gup_import_xcom_batch')
order by routine_name;
