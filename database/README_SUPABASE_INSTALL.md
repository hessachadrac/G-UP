# G-UP Supabase installation

## Recommended installation file

Use **`gup_supabase_install_v1_1.sql`** for a new, empty Supabase project:

- [Open the unified installer](./gup_supabase_install_v1_1.sql)

This single file creates the initial G-UP schema and inserts the identities of all 118 chemical elements.

## Installation steps

1. Open the G-UP project in Supabase.
2. Open **SQL Editor** and create a new query.
3. Copy the complete contents of `gup_supabase_install_v1_1.sql`.
4. Run the query once.
5. Check the result of the final verification queries.

## Important

- This installer is intended for a **new, empty Supabase project**. Do not run it over an existing database without first reviewing the existing schema and taking a backup.
- Do not run the older SQL modules individually after running this installer; the installer already contains the initial schema and element seed.
- The element table contains all 118 element identities. Atomic weights, densities, isotope records, and photon interaction data are not fabricated or silently populated.
- No XCOM photon dataset is included. Photon data must be imported separately with source, version, units, validation, and licensing metadata.
- Public read policies are configured for reference tables. Public write access is not granted. Simulation, experiment, and import-log tables are not opened to anonymous public reads.
- This creates the database layer only. It does not deploy a website, user interface, compute service, MCNP, or Geant4.


## Next migration: XCOM controlled import pipeline

After the initial installer has been executed successfully in Supabase, run:

- `gup_xcom_pipeline_v1_2.sql`

This migration creates private staging tables, batch validation, and a controlled import function. Imported records remain `unverified`; they are not automatically approved for scientific calculations. It does not download XCOM data by itself.

Do not run this migration before the initial installer. Do not use the legacy `xcom_data_import_v09.sql` or `xcom_staging_v10.sql` on top of the unified schema; they target an older, incompatible schema.
