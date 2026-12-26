-- ============================================================
-- G-UP | XCOM import pipeline | v1.2
-- Apply AFTER gup_supabase_install_v1_1.sql
-- Does not contain or fabricate XCOM scientific values.
-- ============================================================

begin;

create table if not exists public.xcom_import_batches (
  batch_id uuid primary key default gen_random_uuid(),
  source_id uuid not null references public.data_sources(source_id),
  dataset_version text not null,
  source_file_name text,
  energy_unit text not null default 'keV'
    check (energy_unit in ('eV','keV','MeV')),
  batch_status text not null default 'staging'
    check (batch_status in ('staging','validated','imported','rejected')),
  records_received integer not null default 0 check (records_received >= 0),
  records_valid integer not null default 0 check (records_valid >= 0),
  records_invalid integer not null default 0 check (records_invalid >= 0),
  records_inserted integer not null default 0 check (records_inserted >= 0),
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  notes text
);

create table if not exists public.xcom_import_rows (
  row_id bigint generated always as identity primary key,
  batch_id uuid not null references public.xcom_import_batches(batch_id) on delete cascade,
  atomic_number smallint not null,
  photon_energy numeric(24,12) not null,
  mass_attenuation_cm2_g numeric(24,14),
  mass_energy_absorption_cm2_g numeric(24,14),
  coherent_cm2_g numeric(24,14),
  incoherent_cm2_g numeric(24,14),
  photoelectric_cm2_g numeric(24,14),
  pair_nuclear_cm2_g numeric(24,14),
  pair_electron_cm2_g numeric(24,14),
  raw_record jsonb,
  validation_status text not null default 'pending'
    check (validation_status in ('pending','valid','invalid','imported','duplicate')),
  validation_message text,
  created_at timestamptz not null default now()
);

create index if not exists idx_xcom_rows_batch on public.xcom_import_rows(batch_id);
create index if not exists idx_xcom_rows_validation on public.xcom_import_rows(validation_status);

create or replace view public.gup_xcom_row_validation as
select
  r.row_id,
  r.batch_id,
  r.atomic_number,
  r.photon_energy,
  b.energy_unit,
  case b.energy_unit
    when 'eV' then r.photon_energy / 1000.0
    when 'keV' then r.photon_energy
    when 'MeV' then r.photon_energy * 1000.0
  end as photon_energy_keV,
  r.mass_attenuation_cm2_g,
  r.mass_energy_absorption_cm2_g,
  r.coherent_cm2_g,
  r.incoherent_cm2_g,
  r.photoelectric_cm2_g,
  r.pair_nuclear_cm2_g,
  r.pair_electron_cm2_g,
  case
    when e.element_id is null then 'Unknown atomic number'
    when r.photon_energy <= 0 then 'Photon energy must be positive'
    when r.mass_attenuation_cm2_g is null then 'Total mass attenuation coefficient is required'
    when r.mass_attenuation_cm2_g < 0 then 'Negative total mass attenuation coefficient'
    when r.mass_energy_absorption_cm2_g < 0
      or r.coherent_cm2_g < 0 or r.incoherent_cm2_g < 0
      or r.photoelectric_cm2_g < 0 or r.pair_nuclear_cm2_g < 0
      or r.pair_electron_cm2_g < 0 then 'Negative coefficient'
    else 'valid'
  end as validation_message
from public.xcom_import_rows r
join public.xcom_import_batches b on b.batch_id = r.batch_id
left join public.elements e on e.atomic_number = r.atomic_number;

create or replace function public.gup_validate_xcom_batch(p_batch_id uuid)
returns table(valid_rows integer, invalid_rows integer)
language plpgsql
security invoker
set search_path = public
as $$
begin
  if not exists (
    select 1 from public.xcom_import_batches
    where batch_id = p_batch_id and batch_status = 'staging'
  ) then
    raise exception 'Batch does not exist or is not in staging state';
  end if;

  update public.xcom_import_rows r
  set validation_status = case
        when v.validation_message = 'valid' then 'valid'
        else 'invalid'
      end,
      validation_message = case
        when v.validation_message = 'valid' then null
        else v.validation_message
      end
  from public.gup_xcom_row_validation v
  where r.row_id = v.row_id and r.batch_id = p_batch_id;

  update public.xcom_import_batches b
  set records_received = x.total_count,
      records_valid = x.valid_count,
      records_invalid = x.invalid_count,
      batch_status = case when x.valid_count > 0 then 'validated' else 'rejected' end
  from (
    select count(*)::integer as total_count,
           count(*) filter (where validation_status = 'valid')::integer as valid_count,
           count(*) filter (where validation_status = 'invalid')::integer as invalid_count
    from public.xcom_import_rows
    where batch_id = p_batch_id
  ) x
  where b.batch_id = p_batch_id;

  return query
  select b.records_valid, b.records_invalid
  from public.xcom_import_batches b
  where b.batch_id = p_batch_id;
end;
$$;

create or replace function public.gup_import_validated_xcom_batch(p_batch_id uuid)
returns table(inserted_rows integer, duplicate_rows integer)
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_source_id uuid;
  v_dataset_version text;
  v_inserted integer := 0;
  v_before integer := 0;
  v_after integer := 0;
begin
  select source_id, dataset_version
    into v_source_id, v_dataset_version
  from public.xcom_import_batches
  where batch_id = p_batch_id and batch_status = 'validated'
  for update;

  if not found then
    raise exception 'Batch does not exist or has not been validated';
  end if;

  if v_dataset_version is null or length(trim(v_dataset_version)) = 0 then
    raise exception 'A non-empty dataset version is required';
  end if;

  select count(*) into v_before
  from public.xcom_import_rows
  where batch_id = p_batch_id and validation_status = 'valid';

  insert into public.photon_data (
    element_id, photon_energy_keV, mass_attenuation_cm2_g,
    mass_energy_absorption_cm2_g, photoelectric_cm2_g,
    incoherent_cm2_g, coherent_cm2_g, pair_nuclear_cm2_g,
    pair_electron_cm2_g, source_id, dataset_version, data_status,
    verification_notes
  )
  select
    e.element_id,
    case b.energy_unit
      when 'eV' then r.photon_energy / 1000.0
      when 'keV' then r.photon_energy
      when 'MeV' then r.photon_energy * 1000.0
    end,
    r.mass_attenuation_cm2_g,
    r.mass_energy_absorption_cm2_g,
    r.photoelectric_cm2_g,
    r.incoherent_cm2_g,
    r.coherent_cm2_g,
    r.pair_nuclear_cm2_g,
    r.pair_electron_cm2_g,
    b.source_id,
    b.dataset_version,
    'unverified',
    'Imported from XCOM staging; requires independent verification before scientific use.'
  from public.xcom_import_rows r
  join public.xcom_import_batches b on b.batch_id = r.batch_id
  join public.elements e on e.atomic_number = r.atomic_number
  where r.batch_id = p_batch_id
    and r.validation_status = 'valid'
  on conflict do nothing;

  get diagnostics v_inserted = row_count;

  update public.xcom_import_rows r
  set validation_status = case
    when exists (
      select 1 from public.photon_data p
      join public.elements e on e.element_id = p.element_id
      join public.xcom_import_batches b on b.batch_id = p_batch_id
      where e.atomic_number = r.atomic_number
        and p.photon_energy_keV = case b.energy_unit
          when 'eV' then r.photon_energy / 1000.0
          when 'keV' then r.photon_energy
          when 'MeV' then r.photon_energy * 1000.0
        end
        and p.source_id = b.source_id
        and p.dataset_version = b.dataset_version
    ) then 'imported'
    else 'duplicate'
  end
  where r.batch_id = p_batch_id and r.validation_status = 'valid';

  select count(*) into v_after
  from public.xcom_import_rows
  where batch_id = p_batch_id and validation_status = 'duplicate';

  update public.xcom_import_batches
  set batch_status = 'imported',
      records_inserted = v_inserted,
      completed_at = now()
  where batch_id = p_batch_id;

  return query select v_inserted, v_before - v_inserted;
end;
$$;

alter table public.xcom_import_batches enable row level security;
alter table public.xcom_import_rows enable row level security;

-- Staging and import tables are intentionally not publicly readable.
-- Only privileged backend/service-role workflows should write or inspect them.

commit;

-- After applying this migration, the workflow is:
-- 1. Create a data_sources record for the exact XCOM release.
-- 2. Create a xcom_import_batches row with source_id and dataset_version.
-- 3. Insert parsed source records into xcom_import_rows.
-- 4. SELECT * FROM gup_validate_xcom_batch('<batch-uuid>');
-- 5. SELECT * FROM gup_import_validated_xcom_batch('<batch-uuid>');
-- 6. Review imported rows; they remain 'unverified' until reviewed.
