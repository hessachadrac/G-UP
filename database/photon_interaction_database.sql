-- ============================================================
-- G-UP: Gamma Unified Platform
-- Database v0.8
-- Photon Interaction Database
-- PostgreSQL
-- ============================================================

BEGIN;

-- ------------------------------------------------------------
-- 1. PHOTON INTERACTION TYPES
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS photon_interaction_types (
    interaction_id SMALLSERIAL PRIMARY KEY,

    interaction_code VARCHAR(40) NOT NULL UNIQUE,
    interaction_name VARCHAR(150) NOT NULL,

    description TEXT,

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO photon_interaction_types (
    interaction_code,
    interaction_name,
    description
)
VALUES
(
    'PHOTOELECTRIC',
    'Photoelectric absorption',
    'Absorption of a photon by an atomic electron.'
),
(
    'INCOHERENT',
    'Incoherent scattering (Compton)',
    'Inelastic photon scattering by electrons.'
),
(
    'COHERENT',
    'Coherent scattering (Rayleigh)',
    'Elastic scattering of photons by atomic electrons.'
),
(
    'PAIR_NUCLEAR',
    'Nuclear-field pair production',
    'Electron-positron pair production in the nuclear field.'
),
(
    'PAIR_ELECTRON',
    'Electron-field pair production',
    'Electron-positron pair production in the field of an electron.'
)
ON CONFLICT (interaction_code) DO NOTHING;


-- ------------------------------------------------------------
-- 2. PHOTON ENERGY GRID
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS photon_energy_grid (
    energy_id BIGSERIAL PRIMARY KEY,

    energy_keV NUMERIC(20,10) NOT NULL UNIQUE
        CHECK (energy_keV > 0),

    energy_source VARCHAR(100),

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_photon_energy_grid
ON photon_energy_grid(energy_keV);


-- ------------------------------------------------------------
-- 3. PHOTON DATA QUALITY AND PROVENANCE
-- ------------------------------------------------------------

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS data_status VARCHAR(30)
DEFAULT 'unverified';

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS uncertainty_percent NUMERIC(12,6);

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS interpolation_method VARCHAR(100);

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS source_table TEXT;

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS verification_notes TEXT;


-- ------------------------------------------------------------
-- 4. VALIDATION RULES
-- ------------------------------------------------------------

ALTER TABLE photon_data
DROP CONSTRAINT IF EXISTS chk_photon_data_status;

ALTER TABLE photon_data
ADD CONSTRAINT chk_photon_data_status
CHECK (
    data_status IN (
        'unverified',
        'verified',
        'calculated',
        'experimental'
    )
);

ALTER TABLE photon_data
DROP CONSTRAINT IF EXISTS chk_photon_uncertainty;

ALTER TABLE photon_data
ADD CONSTRAINT chk_photon_uncertainty
CHECK (
    uncertainty_percent IS NULL
    OR uncertainty_percent >= 0
);


-- ------------------------------------------------------------
-- 5. NON-NEGATIVE PHYSICAL COEFFICIENTS
-- ------------------------------------------------------------

ALTER TABLE photon_data
DROP CONSTRAINT IF EXISTS chk_photon_coefficients;

ALTER TABLE photon_data
ADD CONSTRAINT chk_photon_coefficients
CHECK (
    (mass_attenuation_cm2_g IS NULL
        OR mass_attenuation_cm2_g >= 0)
    AND
    (mass_energy_absorption_cm2_g IS NULL
        OR mass_energy_absorption_cm2_g >= 0)
    AND
    (photoelectric_cm2_g IS NULL
        OR photoelectric_cm2_g >= 0)
    AND
    (incoherent_cm2_g IS NULL
        OR incoherent_cm2_g >= 0)
    AND
    (coherent_cm2_g IS NULL
        OR coherent_cm2_g >= 0)
    AND
    (pair_nuclear_cm2_g IS NULL
        OR pair_nuclear_cm2_g >= 0)
    AND
    (pair_electron_cm2_g IS NULL
        OR pair_electron_cm2_g >= 0)
);


-- ------------------------------------------------------------
-- 6. PREVENT DUPLICATE ELEMENT DATA
-- ------------------------------------------------------------

CREATE UNIQUE INDEX IF NOT EXISTS
uq_photon_element_energy_source_version
ON photon_data (
    element_id,
    photon_energy_keV,
    source_id,
    dataset_version
)
WHERE element_id IS NOT NULL;


-- ------------------------------------------------------------
-- 7. PREVENT DUPLICATE MATERIAL DATA
-- ------------------------------------------------------------

CREATE UNIQUE INDEX IF NOT EXISTS
uq_photon_material_energy_source_version
ON photon_data (
    material_id,
    photon_energy_keV,
    source_id,
    dataset_version
)
WHERE material_id IS NOT NULL;


-- ------------------------------------------------------------
-- 8. DATABASE VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (
    version_number,
    description,
    release_date
)
SELECT
    '0.8',
    'Photon interaction database foundation',
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1
    FROM database_versions
    WHERE version_number = '0.8'
);

COMMIT;


-- ------------------------------------------------------------
-- 9. VERIFICATION
-- ------------------------------------------------------------

SELECT
    interaction_code,
    interaction_name
FROM photon_interaction_types
ORDER BY interaction_id;

SELECT
    column_name,
    data_type
FROM information_schema.columns
WHERE table_name = 'photon_data'
ORDER BY ordinal_position;
