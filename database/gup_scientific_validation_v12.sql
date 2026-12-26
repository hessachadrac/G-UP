-- ============================================================
-- G-UP: Gamma Unified Platform
-- Scientific Data Validation System
-- Version: 1.2
-- File: database/gup_scientific_validation_v12.sql
-- Database: PostgreSQL
-- ============================================================


-- ------------------------------------------------------------
-- 1. PHOTON DATA PHYSICAL VALIDATION
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_photon_physics_validation AS

SELECT
    element_id,
    material_id,
    photon_energy_keV,

    mass_attenuation_cm2_g,
    mass_attenuation_without_coherent_cm2_g,

    photoelectric_cm2_g,
    incoherent_cm2_g,
    coherent_cm2_g,
    pair_nuclear_cm2_g,
    pair_electron_cm2_g,

    source_id,
    data_status,
    dataset_version,

    CASE
        WHEN photon_energy_keV IS NULL
          OR photon_energy_keV <= 0
        THEN 'INVALID_ENERGY'
        ELSE 'OK'
    END AS energy_check,

    CASE
        WHEN mass_attenuation_cm2_g < 0
          OR mass_attenuation_without_coherent_cm2_g < 0
          OR photoelectric_cm2_g < 0
          OR incoherent_cm2_g < 0
          OR coherent_cm2_g < 0
          OR pair_nuclear_cm2_g < 0
          OR pair_electron_cm2_g < 0
        THEN 'NEGATIVE_COEFFICIENT'
        ELSE 'OK'
    END AS coefficient_check,

    CASE
        WHEN source_id IS NULL
        THEN 'SOURCE_MISSING'
        ELSE 'OK'
    END AS source_check,

    CASE
        WHEN (element_id IS NULL AND material_id IS NULL)
          OR (element_id IS NOT NULL AND material_id IS NOT NULL)
        THEN 'INVALID_TARGET'
        ELSE 'OK'
    END AS target_check,

    CASE
        WHEN uncertainty_percent < 0
        THEN 'INVALID_UNCERTAINTY'
        ELSE 'OK'
    END AS uncertainty_check,

    CASE
        WHEN photoelectric_cm2_g IS NOT NULL
         AND incoherent_cm2_g IS NOT NULL
         AND coherent_cm2_g IS NOT NULL
         AND pair_nuclear_cm2_g IS NOT NULL
         AND pair_electron_cm2_g IS NOT NULL
        THEN
            photoelectric_cm2_g
            + incoherent_cm2_g
            + coherent_cm2_g
            + pair_nuclear_cm2_g
            + pair_electron_cm2_g
        ELSE NULL
    END AS calculated_component_sum_cm2_g

FROM photon_data;


-- ------------------------------------------------------------
-- 2. TOTAL ATTENUATION CONSISTENCY CHECK
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_attenuation_consistency AS

SELECT
    element_id,
    material_id,
    photon_energy_keV,

    mass_attenuation_cm2_g,
    calculated_component_sum_cm2_g,

    CASE
        WHEN mass_attenuation_cm2_g IS NULL
          OR calculated_component_sum_cm2_g IS NULL
        THEN NULL

        WHEN mass_attenuation_cm2_g = 0
         AND calculated_component_sum_cm2_g = 0
        THEN 0

        WHEN mass_attenuation_cm2_g = 0
        THEN NULL

        ELSE
            ABS(
                mass_attenuation_cm2_g
                - calculated_component_sum_cm2_g
            )
            / ABS(mass_attenuation_cm2_g) * 100
    END AS relative_difference_percent,

    CASE
        WHEN mass_attenuation_cm2_g IS NULL
          OR calculated_component_sum_cm2_g IS NULL
        THEN 'NOT_CHECKED'

        WHEN mass_attenuation_cm2_g = 0
         AND calculated_component_sum_cm2_g = 0
        THEN 'CONSISTENT'

        WHEN mass_attenuation_cm2_g = 0
        THEN 'REVIEW_REQUIRED'

        WHEN
            ABS(
                mass_attenuation_cm2_g
                - calculated_component_sum_cm2_g
            )
            / ABS(mass_attenuation_cm2_g) * 100 <= 5
        THEN 'CONSISTENT'

        ELSE 'REVIEW_REQUIRED'
    END AS consistency_status

FROM gup_photon_physics_validation;


-- ------------------------------------------------------------
-- 3. RECORDS REQUIRING SCIENTIFIC REVIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_records_requiring_review AS

SELECT
    element_id,
    material_id,
    photon_energy_keV,
    mass_attenuation_cm2_g,
    source_id,
    data_status,

    CASE
        WHEN photon_energy_keV IS NULL
          OR photon_energy_keV <= 0
        THEN 'Invalid photon energy'

        WHEN mass_attenuation_cm2_g < 0
        THEN 'Negative total attenuation coefficient'

        WHEN photoelectric_cm2_g < 0
          OR incoherent_cm2_g < 0
          OR coherent_cm2_g < 0
          OR pair_nuclear_cm2_g < 0
          OR pair_electron_cm2_g < 0
        THEN 'Negative interaction coefficient'

        WHEN source_id IS NULL
        THEN 'Missing scientific source'

        WHEN uncertainty_percent < 0
        THEN 'Invalid uncertainty'

        WHEN (element_id IS NULL AND material_id IS NULL)
          OR (element_id IS NOT NULL AND material_id IS NOT NULL)
        THEN 'Invalid element/material assignment'

        ELSE 'Additional review required'
    END AS review_reason

FROM gup_photon_physics_validation

WHERE
    photon_energy_keV IS NULL
    OR photon_energy_keV <= 0
    OR mass_attenuation_cm2_g < 0
    OR photoelectric_cm2_g < 0
    OR incoherent_cm2_g < 0
    OR coherent_cm2_g < 0
    OR pair_nuclear_cm2_g < 0
    OR pair_electron_cm2_g < 0
    OR source_id IS NULL
    OR uncertainty_percent < 0
    OR (element_id IS NULL AND material_id IS NULL)
    OR (element_id IS NOT NULL AND material_id IS NOT NULL);


-- ------------------------------------------------------------
-- 4. SCIENTIFIC VALIDATION SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_scientific_validation_summary AS

SELECT

    COUNT(*) AS total_records,

    COUNT(*) FILTER (
        WHERE energy_check = 'OK'
    ) AS valid_energy_records,

    COUNT(*) FILTER (
        WHERE energy_check = 'INVALID_ENERGY'
    ) AS invalid_energy_records,

    COUNT(*) FILTER (
        WHERE coefficient_check = 'OK'
    ) AS nonnegative_coefficient_records,

    COUNT(*) FILTER (
        WHERE coefficient_check = 'NEGATIVE_COEFFICIENT'
    ) AS negative_coefficient_records,

    COUNT(*) FILTER (
        WHERE source_check = 'OK'
    ) AS records_with_source,

    COUNT(*) FILTER (
        WHERE source_check = 'SOURCE_MISSING'
    ) AS records_without_source,

    COUNT(*) FILTER (
        WHERE target_check = 'OK'
    ) AS valid_target_records,

    COUNT(*) FILTER (
        WHERE target_check = 'INVALID_TARGET'
    ) AS invalid_target_records,

    COUNT(*) FILTER (
        WHERE uncertainty_check = 'OK'
    ) AS valid_uncertainty_records,

    COUNT(*) FILTER (
        WHERE uncertainty_check = 'INVALID_UNCERTAINTY'
    ) AS invalid_uncertainty_records

FROM gup_photon_physics_validation;


-- ------------------------------------------------------------
-- 5. ATTENUATION CONSISTENCY SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_attenuation_consistency_summary AS

SELECT

    COUNT(*) AS total_records,

    COUNT(*) FILTER (
        WHERE consistency_status = 'CONSISTENT'
    ) AS consistent_records,

    COUNT(*) FILTER (
        WHERE consistency_status = 'REVIEW_REQUIRED'
    ) AS records_requiring_review,

    COUNT(*) FILTER (
        WHERE consistency_status = 'NOT_CHECKED'
    ) AS records_not_checked

FROM gup_attenuation_consistency;


-- ------------------------------------------------------------
-- 6. DATA STATUS SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_data_status_summary AS

SELECT
    data_status,
    COUNT(*) AS record_count

FROM photon_data

GROUP BY data_status;


-- ------------------------------------------------------------
-- 7. VALIDATION VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (
    version_number,
    description
)
SELECT
    '1.2',
    'Scientific data validation and physical consistency checks'
WHERE NOT EXISTS (
    SELECT 1
    FROM database_versions
    WHERE version_number = '1.2'
);


-- ============================================================
-- END OF G-UP SCIENTIFIC VALIDATION SYSTEM v1.2
-- ============================================================
