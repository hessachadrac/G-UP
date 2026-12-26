-- ============================================================
-- G-UP | Supabase initial database installation
-- Version: 1.0.0
-- PostgreSQL 17 / Supabase
-- Safe for a NEW, EMPTY Supabase project.
--
-- IMPORTANT:
-- 1) Run this file once in Supabase SQL Editor.
-- 2) This creates the database structure, not scientific datasets.
-- 3) Public users receive read-only access to published reference data.
-- 4) No invented physical constants or XCOM records are inserted.
-- ============================================================

begin;

create extension if not exists pgcrypto;

-- ---------- Provenance ----------
create table if not exists public.data_sources (
  source_id uuid primary key default gen_random_uuid(),
  source_name text not null,
  organization text,
  publication_title text,
  publication_year integer check (publication_year is null or publication_year between 1000 and 2200),
  url text,
  doi text,
  license_name text,
  access_date date,
  notes text,
  created_at timestamptz not null default now()
);

-- ---------- Elements and isotopes ----------
create table if not exists public.elements (
  element_id integer generated always as identity primary key,
  atomic_number smallint not null unique check (atomic_number between 1 and 118),
  symbol varchar(3) not null unique,
  name text not null unique,
  standard_atomic_weight numeric(18,10),
  notes text,
  created_at timestamptz not null default now()
);

create table if not exists public.isotopes (
  isotope_id bigint generated always as identity primary key,
  element_id integer not null references public.elements(element_id),
  mass_number smallint not null check (mass_number > 0),
  isomer_index smallint not null default 0 check (isomer_index >= 0),
  isotopic_mass_u numeric(24,14) check (isotopic_mass_u is null or isotopic_mass_u > 0),
  natural_abundance_fraction numeric(18,15) check (natural_abundance_fraction is null or natural_abundance_fraction between 0 and 1),
  half_life_seconds numeric(30,12) check (half_life_seconds is null or half_life_seconds > 0),
  stability_status text not null default 'unknown' check (stability_status in ('stable','radioactive','unknown')),
  source_id uuid references public.data_sources(source_id),
  data_status text not null default 'unverified' check (data_status in ('unverified','verified','rejected')),
  dataset_version text,
  notes text,
  created_at timestamptz not null default now(),
  unique(element_id, mass_number, isomer_index)
);

-- ---------- Materials ----------
create table if not exists public.material_categories (
  category_id integer generated always as identity primary key,
  category_code text not null unique,
  category_name text not null,
  description text
);

insert into public.material_categories(category_code, category_name, description) values
 ('ELEMENT','Element','Pure chemical element'),
 ('ISOTOPE','Isotope','Nuclide or nuclear isomer'),
 ('COMPOUND','Compound','Chemical compound'),
 ('POLYMER','Polymer','Polymeric material'),
 ('NANOMATERIAL','Nanomaterial','Material with nanoscale constituents'),
 ('NANOCOMPOSITE','Nanocomposite','Composite containing nanoscale constituents'),
 ('GLASS','Glass','Glass and glass-ceramic material'),
 ('CERAMIC','Ceramic','Ceramic material'),
 ('CONCRETE','Concrete','Cementitious and concrete material'),
 ('ALLOY','Alloy','Metallic alloy'),
 ('COMPOSITE','Composite','Multiphase composite'),
 ('HYBRID','Hybrid','Hybrid material'),
 ('MULTILAYER','Multilayer','Layered material')
on conflict (category_code) do nothing;

create table if not exists public.materials (
  material_id bigint generated always as identity primary key,
  material_name text not null,
  formula text,
  category_id integer references public.material_categories(category_id),
  cas_number text,
  description text,
  created_by uuid,
  data_status text not null default 'unverified' check (data_status in ('unverified','verified','rejected')),
  source_id uuid references public.data_sources(source_id),
  created_at timestamptz not null default now()
);

create table if not exists public.material_constituents (
  constituent_id bigint generated always as identity primary key,
  material_id bigint not null references public.materials(material_id) on delete cascade,
  constituent_type text not null check (constituent_type in ('ELEMENT','ISOTOPE','MATERIAL')),
  element_id integer references public.elements(element_id),
  isotope_id bigint references public.isotopes(isotope_id),
  component_material_id bigint references public.materials(material_id),
  mass_fraction numeric(18,15) check (mass_fraction is null or mass_fraction between 0 and 1),
  atom_fraction numeric(18,15) check (atom_fraction is null or atom_fraction between 0 and 1),
  volume_fraction numeric(18,15) check (volume_fraction is null or volume_fraction between 0 and 1),
  source_id uuid references public.data_sources(source_id),
  notes text,
  created_at timestamptz not null default now(),
  check (
    (constituent_type = 'ELEMENT' and element_id is not null and isotope_id is null and component_material_id is null)
    or (constituent_type = 'ISOTOPE' and isotope_id is not null and element_id is null and component_material_id is null)
    or (constituent_type = 'MATERIAL' and component_material_id is not null and element_id is null and isotope_id is null)
  ),
  check (component_material_id is null or component_material_id <> material_id)
);

-- ---------- Photon interaction data ----------
create table if not exists public.photon_data (
  photon_data_id bigint generated always as identity primary key,
  element_id integer references public.elements(element_id),
  material_id bigint references public.materials(material_id),
  photon_energy_keV numeric(20,10) not null check (photon_energy_keV > 0),
  mass_attenuation_cm2_g numeric(24,14) check (mass_attenuation_cm2_g is null or mass_attenuation_cm2_g >= 0),
  mass_energy_absorption_cm2_g numeric(24,14) check (mass_energy_absorption_cm2_g is null or mass_energy_absorption_cm2_g >= 0),
  photoelectric_cm2_g numeric(24,14) check (photoelectric_cm2_g is null or photoelectric_cm2_g >= 0),
  incoherent_cm2_g numeric(24,14) check (incoherent_cm2_g is null or incoherent_cm2_g >= 0),
  coherent_cm2_g numeric(24,14) check (coherent_cm2_g is null or coherent_cm2_g >= 0),
  pair_nuclear_cm2_g numeric(24,14) check (pair_nuclear_cm2_g is null or pair_nuclear_cm2_g >= 0),
  pair_electron_cm2_g numeric(24,14) check (pair_electron_cm2_g is null or pair_electron_cm2_g >= 0),
  source_id uuid not null references public.data_sources(source_id),
  calculation_method text,
  dataset_version text not null,
  data_status text not null default 'unverified' check (data_status in ('unverified','verified','calculated','experimental','rejected')),
  uncertainty_percent numeric(12,6) check (uncertainty_percent is null or uncertainty_percent >= 0),
  energy_edge_note text,
  verification_notes text,
  created_at timestamptz not null default now(),
  check ((element_id is not null and material_id is null) or (element_id is null and material_id is not null))
);

create unique index if not exists uq_photon_element_dataset
 on public.photon_data(element_id, photon_energy_keV, source_id, dataset_version)
 where element_id is not null;
create unique index if not exists uq_photon_material_dataset
 on public.photon_data(material_id, photon_energy_keV, source_id, dataset_version)
 where material_id is not null;
create index if not exists idx_photon_energy on public.photon_data(photon_energy_keV);
create index if not exists idx_photon_status on public.photon_data(data_status);

-- ---------- Density and shielding calculations ----------
create table if not exists public.material_density_data (
  density_record_id bigint generated always as identity primary key,
  material_id bigint not null references public.materials(material_id) on delete cascade,
  density_g_cm3 numeric(18,10) not null check (density_g_cm3 > 0),
  temperature_K numeric(16,6),
  pressure_Pa numeric(20,6),
  uncertainty_value numeric(18,10) check (uncertainty_value is null or uncertainty_value >= 0),
  uncertainty_type text,
  measurement_method text,
  source_id uuid not null references public.data_sources(source_id),
  data_status text not null default 'unverified' check (data_status in ('unverified','verified','experimental','rejected')),
  dataset_version text,
  created_at timestamptz not null default now()
);

create table if not exists public.shielding_scenarios (
  scenario_id bigint generated always as identity primary key,
  scenario_name text not null,
  material_id bigint not null references public.materials(material_id),
  photon_energy_keV numeric(20,10) not null check (photon_energy_keV > 0),
  thickness_cm numeric(18,8) not null check (thickness_cm > 0),
  description text,
  created_at timestamptz not null default now()
);

-- Narrow-beam primary uncollided beam only; no buildup/scatter correction.
create or replace view public.gup_element_attenuation as
select p.element_id, p.photon_energy_keV, p.mass_attenuation_cm2_g,
       p.source_id, p.dataset_version, p.uncertainty_percent
from public.photon_data p
where p.element_id is not null
  and p.data_status = 'verified'
  and p.mass_attenuation_cm2_g is not null;

create or replace view public.gup_material_mass_attenuation as
select mc.material_id, p.photon_energy_keV, p.source_id, p.dataset_version,
       sum(mc.mass_fraction * p.mass_attenuation_cm2_g) as mass_attenuation_cm2_g
from public.material_constituents mc
join public.photon_data p
  on p.element_id = mc.element_id
 and p.data_status = 'verified'
 and p.mass_attenuation_cm2_g is not null
where mc.constituent_type = 'ELEMENT'
  and mc.mass_fraction is not null
  and not exists (
    select 1 from public.material_constituents unsupported
    where unsupported.material_id = mc.material_id
      and unsupported.constituent_type <> 'ELEMENT'
  )
group by mc.material_id, p.photon_energy_keV, p.source_id, p.dataset_version
having abs(sum(mc.mass_fraction) - 1) < 0.000001;

create or replace view public.gup_shielding_scenario_results as
select s.scenario_id, s.scenario_name, s.material_id, s.photon_energy_keV,
       s.thickness_cm, d.density_g_cm3,
       a.mass_attenuation_cm2_g,
       (a.mass_attenuation_cm2_g * d.density_g_cm3) as linear_attenuation_cm_inv,
       exp(-(a.mass_attenuation_cm2_g * d.density_g_cm3) * s.thickness_cm) as uncollided_transmission_fraction,
       (1 - exp(-(a.mass_attenuation_cm2_g * d.density_g_cm3) * s.thickness_cm)) * 100 as uncollided_attenuation_percent
from public.shielding_scenarios s
join public.material_density_data d
  on d.material_id = s.material_id and d.data_status = 'verified'
join public.gup_material_mass_attenuation a
  on a.material_id = s.material_id and a.photon_energy_keV = s.photon_energy_keV;

-- ---------- Simulation and experimental records ----------
create table if not exists public.simulation_runs (
  simulation_id bigint generated always as identity primary key,
  material_id bigint references public.materials(material_id),
  software_name text not null,
  software_version text,
  physics_model text,
  source_description text,
  energy_keV numeric(20,10),
  geometry_description text,
  input_hash text,
  run_status text not null default 'planned' check (run_status in ('planned','running','completed','failed')),
  source_id uuid references public.data_sources(source_id),
  created_at timestamptz not null default now()
);

create table if not exists public.simulation_results (
  result_id bigint generated always as identity primary key,
  simulation_id bigint not null references public.simulation_runs(simulation_id) on delete cascade,
  result_name text not null,
  result_value numeric(24,14),
  unit text,
  statistical_uncertainty numeric(18,10),
  notes text,
  created_at timestamptz not null default now()
);

create table if not exists public.experimental_data (
  experimental_id bigint generated always as identity primary key,
  material_id bigint references public.materials(material_id),
  experiment_name text not null,
  measured_quantity text not null,
  measured_value numeric(24,14),
  unit text,
  uncertainty numeric(18,10),
  method text,
  instrument text,
  source_id uuid references public.data_sources(source_id),
  data_status text not null default 'unverified' check (data_status in ('unverified','verified','rejected')),
  created_at timestamptz not null default now()
);

-- ---------- Import audit ----------
create table if not exists public.photon_import_log (
  import_id bigint generated always as identity primary key,
  source_id uuid references public.data_sources(source_id),
  source_file_name text,
  dataset_version text,
  records_received integer not null default 0,
  records_inserted integer not null default 0,
  records_rejected integer not null default 0,
  import_status text not null default 'pending' check (import_status in ('pending','completed','failed')),
  details jsonb,
  imported_at timestamptz not null default now()
);

create table if not exists public.database_versions (
  version_id bigint generated always as identity primary key,
  version_number text not null unique,
  description text,
  release_date date not null default current_date
);

insert into public.database_versions(version_number, description)
values ('1.0.0', 'Initial Supabase-compatible G-UP schema')
on conflict (version_number) do nothing;

-- ---------- Row Level Security ----------
-- All tables have RLS enabled. Public access is SELECT-only for
-- reference/scientific tables. No public INSERT/UPDATE/DELETE policies.
do $$
declare t text;
begin
  foreach t in array array[
    'data_sources','elements','isotopes','material_categories','materials',
    'material_constituents','photon_data','material_density_data',
    'shielding_scenarios','simulation_runs','simulation_results',
    'experimental_data','photon_import_log','database_versions'
  ]
  loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

do $$
declare t text;
begin
  foreach t in array array[
    'data_sources','elements','isotopes','material_categories','materials',
    'material_constituents','photon_data','material_density_data',
    'database_versions'
  ]
  loop
    execute format(
      'create policy %I on public.%I for select to anon, authenticated using (true)',
      'gup_public_read_' || t, t
    );
  end loop;
end $$;

commit;

-- ---------- Installation verification ----------
select current_database() as database_name, version() as postgresql_version;
select table_name
from information_schema.tables
where table_schema = 'public' and table_type = 'BASE TABLE'
  and table_name in (
    'data_sources','elements','isotopes','materials','material_constituents',
    'photon_data','material_density_data','shielding_scenarios',
    'simulation_runs','simulation_results','experimental_data'
  )
order by table_name;


-- ============================================================
-- G-UP v1.1 addition: seed all 118 element identities
-- Atomic weights remain NULL until sourced property imports.
-- ============================================================

-- G-UP | Element identity seed | v1.0
-- Compatible with database/gup_supabase_install_v1.sql
-- Inserts the 118 officially named chemical elements.
-- Atomic weights are intentionally NULL here; they require a separately
-- versioned, sourced scientific-property import.

begin;

insert into public.elements (atomic_number, symbol, name)
values
  (1, 'H', 'Hydrogen'),
  (2, 'He', 'Helium'),
  (3, 'Li', 'Lithium'),
  (4, 'Be', 'Beryllium'),
  (5, 'B', 'Boron'),
  (6, 'C', 'Carbon'),
  (7, 'N', 'Nitrogen'),
  (8, 'O', 'Oxygen'),
  (9, 'F', 'Fluorine'),
  (10, 'Ne', 'Neon'),
  (11, 'Na', 'Sodium'),
  (12, 'Mg', 'Magnesium'),
  (13, 'Al', 'Aluminium'),
  (14, 'Si', 'Silicon'),
  (15, 'P', 'Phosphorus'),
  (16, 'S', 'Sulfur'),
  (17, 'Cl', 'Chlorine'),
  (18, 'Ar', 'Argon'),
  (19, 'K', 'Potassium'),
  (20, 'Ca', 'Calcium'),
  (21, 'Sc', 'Scandium'),
  (22, 'Ti', 'Titanium'),
  (23, 'V', 'Vanadium'),
  (24, 'Cr', 'Chromium'),
  (25, 'Mn', 'Manganese'),
  (26, 'Fe', 'Iron'),
  (27, 'Co', 'Cobalt'),
  (28, 'Ni', 'Nickel'),
  (29, 'Cu', 'Copper'),
  (30, 'Zn', 'Zinc'),
  (31, 'Ga', 'Gallium'),
  (32, 'Ge', 'Germanium'),
  (33, 'As', 'Arsenic'),
  (34, 'Se', 'Selenium'),
  (35, 'Br', 'Bromine'),
  (36, 'Kr', 'Krypton'),
  (37, 'Rb', 'Rubidium'),
  (38, 'Sr', 'Strontium'),
  (39, 'Y', 'Yttrium'),
  (40, 'Zr', 'Zirconium'),
  (41, 'Nb', 'Niobium'),
  (42, 'Mo', 'Molybdenum'),
  (43, 'Tc', 'Technetium'),
  (44, 'Ru', 'Ruthenium'),
  (45, 'Rh', 'Rhodium'),
  (46, 'Pd', 'Palladium'),
  (47, 'Ag', 'Silver'),
  (48, 'Cd', 'Cadmium'),
  (49, 'In', 'Indium'),
  (50, 'Sn', 'Tin'),
  (51, 'Sb', 'Antimony'),
  (52, 'Te', 'Tellurium'),
  (53, 'I', 'Iodine'),
  (54, 'Xe', 'Xenon'),
  (55, 'Cs', 'Caesium'),
  (56, 'Ba', 'Barium'),
  (57, 'La', 'Lanthanum'),
  (58, 'Ce', 'Cerium'),
  (59, 'Pr', 'Praseodymium'),
  (60, 'Nd', 'Neodymium'),
  (61, 'Pm', 'Promethium'),
  (62, 'Sm', 'Samarium'),
  (63, 'Eu', 'Europium'),
  (64, 'Gd', 'Gadolinium'),
  (65, 'Tb', 'Terbium'),
  (66, 'Dy', 'Dysprosium'),
  (67, 'Ho', 'Holmium'),
  (68, 'Er', 'Erbium'),
  (69, 'Tm', 'Thulium'),
  (70, 'Yb', 'Ytterbium'),
  (71, 'Lu', 'Lutetium'),
  (72, 'Hf', 'Hafnium'),
  (73, 'Ta', 'Tantalum'),
  (74, 'W', 'Tungsten'),
  (75, 'Re', 'Rhenium'),
  (76, 'Os', 'Osmium'),
  (77, 'Ir', 'Iridium'),
  (78, 'Pt', 'Platinum'),
  (79, 'Au', 'Gold'),
  (80, 'Hg', 'Mercury'),
  (81, 'Tl', 'Thallium'),
  (82, 'Pb', 'Lead'),
  (83, 'Bi', 'Bismuth'),
  (84, 'Po', 'Polonium'),
  (85, 'At', 'Astatine'),
  (86, 'Rn', 'Radon'),
  (87, 'Fr', 'Francium'),
  (88, 'Ra', 'Radium'),
  (89, 'Ac', 'Actinium'),
  (90, 'Th', 'Thorium'),
  (91, 'Pa', 'Protactinium'),
  (92, 'U', 'Uranium'),
  (93, 'Np', 'Neptunium'),
  (94, 'Pu', 'Plutonium'),
  (95, 'Am', 'Americium'),
  (96, 'Cm', 'Curium'),
  (97, 'Bk', 'Berkelium'),
  (98, 'Cf', 'Californium'),
  (99, 'Es', 'Einsteinium'),
  (100, 'Fm', 'Fermium'),
  (101, 'Md', 'Mendelevium'),
  (102, 'No', 'Nobelium'),
  (103, 'Lr', 'Lawrencium'),
  (104, 'Rf', 'Rutherfordium'),
  (105, 'Db', 'Dubnium'),
  (106, 'Sg', 'Seaborgium'),
  (107, 'Bh', 'Bohrium'),
  (108, 'Hs', 'Hassium'),
  (109, 'Mt', 'Meitnerium'),
  (110, 'Ds', 'Darmstadtium'),
  (111, 'Rg', 'Roentgenium'),
  (112, 'Cn', 'Copernicium'),
  (113, 'Nh', 'Nihonium'),
  (114, 'Fl', 'Flerovium'),
  (115, 'Mc', 'Moscovium'),
  (116, 'Lv', 'Livermorium'),
  (117, 'Ts', 'Tennessine'),
  (118, 'Og', 'Oganesson')
on conflict (atomic_number) do update
set symbol = excluded.symbol,
    name = excluded.name;

commit;

-- Expected verification: 118 rows.
select count(*) as element_count,
       min(atomic_number) as minimum_atomic_number,
       max(atomic_number) as maximum_atomic_number
from public.elements;
