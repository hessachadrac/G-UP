# G-UP
**Open Scientific Radiation and Materials Database**

G-UP is being developed as an open, source-traceable scientific database for elements, isotopes, compounds, polymers, nanocomposites, glasses, ceramics, concrete, alloys, and shielding materials.

## Database installation

For a new, empty Supabase project, use the unified installer:

- [G-UP Supabase installer v1.1](database/gup_supabase_install_v1_1.sql)
- [Supabase installation instructions](database/README_SUPABASE_INSTALL.md)

The unified installer creates the initial PostgreSQL schema and inserts the identities of all 118 chemical elements.

## Scientific data policy

Scientific values are not fabricated. Atomic weights, densities, isotope properties, photon interaction coefficients, and experimental or simulation results must be added with source, version, units, validation status, and applicable license information.

## Current development status

The SQL database foundation and initial element identity seed are committed. The Supabase SQL script still needs to be executed in the Supabase project. This repository does not yet represent a deployed public website or a live computational service.
