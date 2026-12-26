-- ============================================================
-- G-UP: Gamma Unified Platform
-- Photon Attenuation Calculation Engine
-- Version: 1.5
-- File: database/gup_photon_calculation_v15.sql
-- Database: PostgreSQL
-- ============================================================


-- ------------------------------------------------------------
-- 1. MATERIAL DENSITY DATA
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS material_density_data (

    density_record_id BIGSERIAL PRIMARY KEY,

    material_id INTEGER NOT NULL
        REFERENCES materials(material_id)
        ON DELETE CASCADE,

    density_g_cm3 NUMERIC(18,10) NOT NULL,

    temperature_K NUMERIC(16,6),

    pressure_Pa NUMERIC(20,6),

    measurement_method VARCHAR(150),

    uncertainty_value NUMERIC(18,10),

    uncertainty_type VARCHAR(50),

    source_id UUID NOT NULL
        REFERENCES data_sources(source_id),

    data_status VARCHAR(30) NOT NULL DEFAULT 'unverified',

    dataset_version VARCHAR(30),

    notes TEXT,

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,

    CHECK (density_g_cm3 > 0),

    CHECK (
        uncertainty_value IS NULL
        OR uncertainty_value >= 0
    ),

    CHECK (
        data_status IN (
            'unverified',
            'verified',
            'calculated',
            'experimental',
            'rejected'
        )
    )
);


CREATE INDEX IF NOT EXISTS idx_material_density_material
ON material_density_data(material_id);


CREATE INDEX IF NOT EXISTS idx_material_density_status
ON material_density_data(data_status);


-- ------------------------------------------------------------
-- 2. MATERIAL COMPOSITION READINESS
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_material_calculation_readiness AS

SELECT

    mc.material_id,

    COUNT(*) AS component_records,

    COUNT(*) FILTER (
        WHERE mc.component_kind = 'ELEMENT'
          AND mc.element_id IS NOT NULL
          AND mc.mass_fraction IS NOT NULL
    ) AS valid_element_components,

    COUNT(*) FILTER (
        WHERE mc.component_kind <> 'ELEMENT'
           OR mc.element_id IS NULL
           OR mc.mass_fraction IS NULL
    ) AS unsupported_components,

    SUM(mc.mass_fraction) AS total_mass_fraction,

    CASE

        WHEN COUNT(*) = 0
        THEN 'NO_COMPOSITION'

        WHEN COUNT(*) FILTER (
            WHERE mc.component_kind <> 'ELEMENT'
               OR mc.element_id IS NULL
               OR mc.mass_fraction IS NULL
        ) > 0
        THEN 'UNSUPPORTED_COMPONENTS'

        WHEN ABS(SUM(mc.mass_fraction) - 1.0) > 0.000001
        THEN 'INVALID_MASS_FRACTIONS'

        ELSE 'READY_FOR_ELEMENTAL_CALCULATION'

    END AS calculation_status

FROM material_constituents mc

GROUP BY mc.material_id;


-- ------------------------------------------------------------
-- 3. MASS ATTENUATION CALCULATION
-- ------------------------------------------------------------
-- Mixture rule:
-- (mu/rho)_mix = SUM(w_i * (mu/rho)_i)
--
-- Only verified elemental photon records are used.
-- Source and dataset version must match across components.
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_material_mass_attenuation AS

WITH composition AS (

    SELECT

        material_id,

        element_id,

        SUM(mass_fraction) AS mass_fraction

    FROM material_constituents

    WHERE component_kind = 'ELEMENT'
      AND element_id IS NOT NULL
      AND mass_fraction IS NOT NULL

    GROUP BY
        material_id,
        element_id

),

expected AS (

    SELECT

        material_id,

        COUNT(*) AS expected_element_count,

        SUM(mass_fraction) AS total_mass_fraction

    FROM composition

    GROUP BY material_id

),

calculated AS (

    SELECT

        c.material_id,

        p.photon_energy_keV,

        p.source_id,

        p.dataset_version,

        COUNT(DISTINCT c.element_id) AS available_element_count,

        SUM(
            c.mass_fraction *
            p.mass_attenuation_cm2_g
        ) AS mass_attenuation_cm2_g,

        SUM(
            c.mass_fraction *
            p.photoelectric_cm2_g
        ) AS photoelectric_cm2_g,

        SUM(
            c.mass_fraction *
            p.incoherent_cm2_g
        ) AS incoherent_cm2_g,

        SUM(
            c.mass_fraction *
            p.coherent_cm2_g
        ) AS coherent_cm2_g,

        SUM(
            c.mass_fraction *
            p.pair_nuclear_cm2_g
        ) AS pair_nuclear_cm2_g,

        SUM(
            c.mass_fraction *
            p.pair_electron_cm2_g
        ) AS pair_electron_cm2_g

    FROM composition c

    JOIN photon_data p
        ON p.element_id = c.element_id

    WHERE p.data_status = 'verified'
      AND p.mass_attenuation_cm2_g IS NOT NULL

    GROUP BY

        c.material_id,

        p.photon_energy_keV,

        p.source_id,

        p.dataset_version

)

SELECT

    x.material_id,

    x.photon_energy_keV,

    x.source_id,

    x.dataset_version,

    x.available_element_count,

    e.expected_element_count,

    e.total_mass_fraction,

    x.mass_attenuation_cm2_g,

    x.photoelectric_cm2_g,

    x.incoherent_cm2_g,

    x.coherent_cm2_g,

    x.pair_nuclear_cm2_g,

    x.pair_electron_cm2_g,

    CASE

        WHEN x.available_element_count <>
             e.expected_element_count
        THEN 'INCOMPLETE_COMPONENT_DATA'

        WHEN ABS(e.total_mass_fraction - 1.0) > 0.000001
        THEN 'INVALID_MASS_FRACTIONS'

        ELSE 'CALCULATED'

    END AS calculation_status

FROM calculated x

JOIN expected e
    ON e.material_id = x.material_id;


-- ------------------------------------------------------------
-- 4. VERIFIED MATERIAL DENSITY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_verified_material_density AS

SELECT

    density_record_id,

    material_id,

    density_g_cm3,

    temperature_K,

    pressure_Pa,

    uncertainty_value,

    source_id,

    dataset_version

FROM material_density_data

WHERE data_status = 'verified';


-- ------------------------------------------------------------
-- 5. LINEAR ATTENUATION, HVL AND TVL
-- ------------------------------------------------------------
--
-- mu = rho * (mu/rho)
--
-- HVL = ln(2) / mu
--
-- TVL = ln(10) / mu
--
-- MFP = 1 / mu
--
-- Units:
-- mu: cm^-1
-- HVL, TVL, MFP: cm
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_material_shielding_parameters AS

SELECT

    a.material_id,

    a.photon_energy_keV,

    a.source_id AS photon_source_id,

    a.dataset_version AS photon_dataset_version,

    d.density_g_cm3,

    d.source_id AS density_source_id,

    d.dataset_version AS density_dataset_version,

    a.mass_attenuation_cm2_g,

    (
        d.density_g_cm3 *
        a.mass_attenuation_cm2_g
    ) AS linear_attenuation_cm_inv,

    (
        LN(2.0) /
        (
            d.density_g_cm3 *
            a.mass_attenuation_cm2_g
        )
    ) AS hvl_cm,

    (
        LN(10.0) /
        (
            d.density_g_cm3 *
            a.mass_attenuation_cm2_g
        )
    ) AS tvl_cm,

    (
        1.0 /
        (
            d.density_g_cm3 *
            a.mass_attenuation_cm2_g
        )
    ) AS mean_free_path_cm

FROM gup_material_mass_attenuation a

JOIN gup_verified_material_density d
    ON d.material_id = a.material_id

WHERE a.calculation_status = 'CALCULATED'
  AND a.mass_attenuation_cm2_g > 0;


-- ------------------------------------------------------------
-- 6. MATERIAL CALCULATION SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_material_calculation_summary AS

SELECT

    material_id,

    COUNT(*) AS total_energy_records,

    COUNT(*) FILTER (
        WHERE calculation_status = 'CALCULATED'
    ) AS calculated_records,

    COUNT(*) FILTER (
        WHERE calculation_status = 'INCOMPLETE_COMPONENT_DATA'
    ) AS incomplete_records,

    COUNT(*) FILTER (
        WHERE calculation_status = 'INVALID_MASS_FRACTIONS'
    ) AS invalid_composition_records,

    MIN(photon_energy_keV) AS minimum_energy_keV,

    MAX(photon_energy_keV) AS maximum_energy_keV

FROM gup_material_mass_attenuation

GROUP BY material_id;


-- ------------------------------------------------------------
-- 7. CALCULATION VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (
    version_number,
    description
)

SELECT

    '1.5',

    'Photon mass attenuation, linear attenuation, HVL, TVL and mean free path calculation engine'

WHERE NOT EXISTS (

    SELECT 1

    FROM database_versions

    WHERE version_number = '1.5'
);


-- ============================================================
-- END OF G-UP PHOTON CALCULATION ENGINE v1.5
-- ============================================================
