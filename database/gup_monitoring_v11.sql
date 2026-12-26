-- ============================================================
-- G-UP: Gamma Unified Platform
-- Database Monitoring and Quality Reports
-- Version: 1.1
-- File: database/gup_monitoring_v11.sql
-- Requires: schema.sql, photon_interaction_database.sql,
--           xcom_staging_v10.sql
-- Database: PostgreSQL
-- ============================================================


-- ------------------------------------------------------------
-- 1. GENERAL DATABASE OVERVIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_database_overview AS

SELECT
    (SELECT COUNT(*)
     FROM elements) AS total_elements,

    (SELECT COUNT(*)
     FROM materials) AS total_materials,

    (SELECT COUNT(*)
     FROM material_composition) AS total_composition_records,

    (SELECT COUNT(*)
     FROM photon_data) AS total_photon_records,

    (SELECT COUNT(DISTINCT source_id)
     FROM photon_data
     WHERE source_id IS NOT NULL) AS photon_data_sources,

    (SELECT COUNT(*)
     FROM experimental_data) AS total_experimental_records,

    (SELECT COUNT(*)
     FROM simulation_runs) AS total_simulation_runs,

    (SELECT COUNT(*)
     FROM simulation_results) AS total_simulation_results,

    (SELECT COUNT(*)
     FROM isotopes) AS total_isotopes,

    (SELECT COUNT(*)
     FROM xcom_import_batches) AS total_xcom_batches;


-- ------------------------------------------------------------
-- 2. ELEMENT DATA COMPLETENESS
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_element_completeness AS

SELECT
    element_id,
    atomic_number,
    symbol,
    element_name,

    CASE
        WHEN standard_atomic_weight IS NOT NULL
        THEN TRUE ELSE FALSE
    END AS has_atomic_weight,

    CASE
        WHEN density_g_cm3 IS NOT NULL
        THEN TRUE ELSE FALSE
    END AS has_density,

    CASE
        WHEN melting_point_K IS NOT NULL
        THEN TRUE ELSE FALSE
    END AS has_melting_point,

    CASE
        WHEN boiling_point_K IS NOT NULL
        THEN TRUE ELSE FALSE
    END AS has_boiling_point,

    CASE
        WHEN source_id IS NOT NULL
        THEN TRUE ELSE FALSE
    END AS has_source,

    (
        CASE WHEN standard_atomic_weight IS NULL THEN 1 ELSE 0 END +
        CASE WHEN density_g_cm3 IS NULL THEN 1 ELSE 0 END +
        CASE WHEN melting_point_K IS NULL THEN 1 ELSE 0 END +
        CASE WHEN boiling_point_K IS NULL THEN 1 ELSE 0 END +
        CASE WHEN source_id IS NULL THEN 1 ELSE 0 END
    ) AS missing_field_count

FROM elements;


-- ------------------------------------------------------------
-- 3. ELEMENT COMPLETENESS SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_element_completeness_summary AS

SELECT
    COUNT(*) AS total_elements,

    COUNT(*) FILTER (
        WHERE standard_atomic_weight IS NOT NULL
    ) AS elements_with_atomic_weight,

    COUNT(*) FILTER (
        WHERE density_g_cm3 IS NOT NULL
    ) AS elements_with_density,

    COUNT(*) FILTER (
        WHERE melting_point_K IS NOT NULL
    ) AS elements_with_melting_point,

    COUNT(*) FILTER (
        WHERE boiling_point_K IS NOT NULL
    ) AS elements_with_boiling_point,

    COUNT(*) FILTER (
        WHERE source_id IS NOT NULL
    ) AS elements_with_source,

    COUNT(*) FILTER (
        WHERE standard_atomic_weight IS NULL
           OR density_g_cm3 IS NULL
           OR melting_point_K IS NULL
           OR boiling_point_K IS NULL
           OR source_id IS NULL
    ) AS elements_with_missing_fields

FROM elements;


-- ------------------------------------------------------------
-- 4. PHOTON DATA SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_photon_data_summary AS

SELECT
    data_status,
    dataset_version,

    COUNT(*) AS record_count,

    COUNT(DISTINCT element_id) AS elements_covered,

    COUNT(DISTINCT material_id) AS materials_covered,

    COUNT(DISTINCT source_id) AS sources_used,

    MIN(photon_energy_keV) AS minimum_energy_keV,

    MAX(photon_energy_keV) AS maximum_energy_keV,

    COUNT(*) FILTER (
        WHERE mass_attenuation_cm2_g IS NOT NULL
    ) AS records_with_mass_attenuation,

    COUNT(*) FILTER (
        WHERE photoelectric_cm2_g IS NOT NULL
    ) AS records_with_photoelectric,

    COUNT(*) FILTER (
        WHERE incoherent_cm2_g IS NOT NULL
    ) AS records_with_incoherent_scattering,

    COUNT(*) FILTER (
        WHERE coherent_cm2_g IS NOT NULL
    ) AS records_with_coherent_scattering,

    COUNT(*) FILTER (
        WHERE pair_nuclear_cm2_g IS NOT NULL
    ) AS records_with_nuclear_pair_production,

    COUNT(*) FILTER (
        WHERE pair_electron_cm2_g IS NOT NULL
    ) AS records_with_electron_pair_production

FROM photon_data

GROUP BY
    data_status,
    dataset_version;


-- ------------------------------------------------------------
-- 5. XCOM IMPORT BATCH SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_xcom_batch_summary AS

SELECT
    b.batch_id,
    b.batch_name,
    b.source_version,
    b.energy_unit,
    b.file_name,
    b.batch_status,

    COUNT(s.staging_id) AS total_staging_records,

    COUNT(s.staging_id) FILTER (
        WHERE s.validation_status = 'ready'
    ) AS ready_records,

    COUNT(s.staging_id) FILTER (
        WHERE s.validation_status = 'invalid'
    ) AS invalid_records,

    COUNT(s.staging_id) FILTER (
        WHERE s.validation_status = 'imported'
    ) AS imported_records

FROM xcom_import_batches b

LEFT JOIN xcom_staging s
    ON s.batch_id = b.batch_id

GROUP BY
    b.batch_id,
    b.batch_name,
    b.source_version,
    b.energy_unit,
    b.file_name,
    b.batch_status;


-- ------------------------------------------------------------
-- 6. PHOTON DATA RECORDS WITHOUT SOURCE
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_photon_records_without_source AS

SELECT
    photon_data_id,
    element_id,
    material_id,
    photon_energy_keV,
    mass_attenuation_cm2_g,
    data_status,
    dataset_version

FROM photon_data

WHERE source_id IS NULL;


-- ------------------------------------------------------------
-- 7. PHOTON DATA WITH MISSING TOTAL ATTENUATION
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_photon_records_missing_attenuation AS

SELECT
    photon_data_id,
    element_id,
    material_id,
    photon_energy_keV,
    source_id,
    data_status,
    dataset_version

FROM photon_data

WHERE mass_attenuation_cm2_g IS NULL;


-- ------------------------------------------------------------
-- 8. ELEMENTS WITHOUT PHOTON DATA
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_elements_without_photon_data AS

SELECT
    e.element_id,
    e.atomic_number,
    e.symbol,
    e.element_name

FROM elements e

LEFT JOIN photon_data p
    ON p.element_id = e.element_id

WHERE p.element_id IS NULL;


-- ------------------------------------------------------------
-- 9. MATERIALS WITHOUT PHOTON DATA
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_materials_without_photon_data AS

SELECT
    m.material_id,
    m.material_name

FROM materials m

LEFT JOIN photon_data p
    ON p.material_id = m.material_id

WHERE p.material_id IS NULL;


-- ------------------------------------------------------------
-- 10. PERFORMANCE INDEXES
-- ------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_photon_data_status
ON photon_data (data_status);

CREATE INDEX IF NOT EXISTS idx_photon_data_energy
ON photon_data (photon_energy_keV);

CREATE INDEX IF NOT EXISTS idx_photon_data_element_energy
ON photon_data (element_id, photon_energy_keV);

CREATE INDEX IF NOT EXISTS idx_photon_data_material_energy
ON photon_data (material_id, photon_energy_keV);

CREATE INDEX IF NOT EXISTS idx_xcom_staging_batch
ON xcom_staging (batch_id);


-- ============================================================
-- END OF G-UP MONITORING SYSTEM v1.1
-- ============================================================
