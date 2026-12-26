-- ============================================================
-- G-UP: Gamma Unified Platform
-- Gamma Shielding Scenario and Transmission Engine
-- Version: 1.6
-- File: database/gup_shielding_scenarios_v16.sql
-- Database: PostgreSQL
-- Requires: gup_photon_calculation_v15.sql
-- ============================================================


-- ------------------------------------------------------------
-- 1. SHIELDING SCENARIOS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS shielding_scenarios (

    scenario_id BIGSERIAL PRIMARY KEY,

    scenario_name VARCHAR(200) NOT NULL,

    material_id INTEGER NOT NULL
        REFERENCES materials(material_id),

    photon_energy_keV NUMERIC(18,8) NOT NULL,

    thickness_cm NUMERIC(18,8) NOT NULL,

    description TEXT,

    created_by VARCHAR(150),

    created_at TIMESTAMPTZ
        DEFAULT CURRENT_TIMESTAMP,

    CHECK (photon_energy_keV > 0),

    CHECK (thickness_cm > 0)
);


CREATE INDEX IF NOT EXISTS idx_shielding_scenario_material
ON shielding_scenarios(material_id);


CREATE INDEX IF NOT EXISTS idx_shielding_scenario_energy
ON shielding_scenarios(photon_energy_keV);


-- ------------------------------------------------------------
-- 2. SHIELDING TRANSMISSION CALCULATION
-- ------------------------------------------------------------
--
-- Beer-Lambert law:
--
-- I / I0 = exp(-mu * x)
--
-- Attenuation percentage:
--
-- (1 - I/I0) * 100
--
-- mu: linear attenuation coefficient (cm^-1)
-- x: thickness (cm)
--
-- This calculation describes the uncollided primary beam.
-- Scattered radiation and buildup are not included.
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_shielding_scenario_results AS

SELECT

    s.scenario_id,

    s.scenario_name,

    s.material_id,

    m.material_name,

    s.photon_energy_keV,

    s.thickness_cm,

    p.density_g_cm3,

    p.mass_attenuation_cm2_g,

    p.linear_attenuation_cm_inv,

    p.hvl_cm,

    p.tvl_cm,

    EXP(
        -p.linear_attenuation_cm_inv * s.thickness_cm
    ) AS transmission_fraction,

    EXP(
        -p.linear_attenuation_cm_inv * s.thickness_cm
    ) * 100.0 AS transmission_percent,

    (
        1.0 -
        EXP(
            -p.linear_attenuation_cm_inv * s.thickness_cm
        )
    ) * 100.0 AS attenuation_percent,

    (
        p.linear_attenuation_cm_inv * s.thickness_cm
    ) AS optical_depth,

    p.photon_source_id,

    p.photon_dataset_version,

    p.density_source_id,

    p.density_dataset_version

FROM shielding_scenarios s

JOIN materials m
    ON m.material_id = s.material_id

JOIN gup_material_shielding_parameters p
    ON p.material_id = s.material_id
   AND p.photon_energy_keV = s.photon_energy_keV;


-- ------------------------------------------------------------
-- 3. SCENARIOS WITHOUT CALCULATION RESULTS
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_unresolved_shielding_scenarios AS

SELECT

    s.scenario_id,

    s.scenario_name,

    s.material_id,

    m.material_name,

    s.photon_energy_keV,

    s.thickness_cm,

    CASE

        WHEN NOT EXISTS (
            SELECT 1
            FROM gup_material_mass_attenuation a
            WHERE a.material_id = s.material_id
              AND a.photon_energy_keV = s.photon_energy_keV
        )
        THEN 'PHOTON_DATA_NOT_AVAILABLE'

        WHEN NOT EXISTS (
            SELECT 1
            FROM gup_verified_material_density d
            WHERE d.material_id = s.material_id
        )
        THEN 'VERIFIED_DENSITY_NOT_AVAILABLE'

        WHEN NOT EXISTS (
            SELECT 1
            FROM gup_material_shielding_parameters p
            WHERE p.material_id = s.material_id
              AND p.photon_energy_keV = s.photon_energy_keV
        )
        THEN 'CALCULATION_NOT_READY'

        ELSE 'REVIEW_REQUIRED'

    END AS unresolved_reason

FROM shielding_scenarios s

JOIN materials m
    ON m.material_id = s.material_id

WHERE NOT EXISTS (

    SELECT 1

    FROM gup_shielding_scenario_results r

    WHERE r.scenario_id = s.scenario_id
);


-- ------------------------------------------------------------
-- 4. MATERIAL COMPARISON AT IDENTICAL CONDITIONS
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_shielding_material_comparison AS

SELECT

    photon_energy_keV,

    thickness_cm,

    material_id,

    material_name,

    density_g_cm3,

    mass_attenuation_cm2_g,

    linear_attenuation_cm_inv,

    transmission_percent,

    attenuation_percent,

    hvl_cm,

    tvl_cm,

    photon_source_id,

    photon_dataset_version

FROM gup_shielding_scenario_results;


-- ------------------------------------------------------------
-- 5. SHIELDING PERFORMANCE SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_shielding_performance_summary AS

SELECT

    material_id,

    material_name,

    COUNT(*) AS scenario_count,

    MIN(transmission_percent) AS minimum_transmission_percent,

    MAX(transmission_percent) AS maximum_transmission_percent,

    AVG(transmission_percent) AS average_transmission_percent,

    MIN(attenuation_percent) AS minimum_attenuation_percent,

    MAX(attenuation_percent) AS maximum_attenuation_percent,

    AVG(attenuation_percent) AS average_attenuation_percent

FROM gup_shielding_scenario_results

GROUP BY

    material_id,

    material_name;


-- ------------------------------------------------------------
-- 6. DATABASE VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (
    version_number,
    description
)

SELECT

    '1.6',

    'Gamma shielding scenarios, Beer-Lambert transmission and material comparison'

WHERE NOT EXISTS (

    SELECT 1

    FROM database_versions

    WHERE version_number = '1.6'
);


-- ============================================================
-- END OF G-UP SHIELDING SCENARIOS v1.6
-- ============================================================
