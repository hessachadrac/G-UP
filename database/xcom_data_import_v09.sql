-- ============================================================
-- G-UP: Gamma Unified Platform
-- Version 0.9
-- NIST XCOM data import preparation
-- PostgreSQL
-- ============================================================

BEGIN;

-- ------------------------------------------------------------
-- 1. REGISTER NIST XCOM SOURCE
-- ------------------------------------------------------------

INSERT INTO data_sources (
    source_name,
    organization,
    publication_title,
    publication_year,
    url,
    notes
)
SELECT
    'NIST XCOM SRD 8',
    'National Institute of Standards and Technology',
    'XCOM: Photon Cross Sections Database',
    2010,
    'https://physics.nist.gov/PhysRefData/Xcom/html/xcom1.html',
    'Photon interaction coefficients. Coverage: Z=1-100; 1 keV-100 GeV.'
WHERE NOT EXISTS (
    SELECT 1
    FROM data_sources
    WHERE source_name = 'NIST XCOM SRD 8'
);

-- ------------------------------------------------------------
-- 2. ADD TOTAL ATTENUATION WITHOUT COHERENT SCATTERING
-- ------------------------------------------------------------

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS
mass_attenuation_without_coherent_cm2_g NUMERIC(20,12);

-- ------------------------------------------------------------
-- 3. ADD IMPORT METADATA
-- ------------------------------------------------------------

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS
source_version VARCHAR(50);

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS
import_date TIMESTAMPTZ;

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS
raw_source_record TEXT;

ALTER TABLE photon_data
ADD COLUMN IF NOT EXISTS
energy_unit VARCHAR(10) DEFAULT 'keV';

-- ------------------------------------------------------------
-- 4. VALIDATE ENERGY UNIT
-- ------------------------------------------------------------

ALTER TABLE photon_data
DROP CONSTRAINT IF EXISTS chk_photon_energy_unit;

ALTER TABLE photon_data
ADD CONSTRAINT chk_photon_energy_unit
CHECK (energy_unit IN ('keV', 'MeV'));

-- ------------------------------------------------------------
-- 5. VALIDATE ADDITIONAL COEFFICIENT
-- ------------------------------------------------------------

ALTER TABLE photon_data
DROP CONSTRAINT IF EXISTS chk_attenuation_without_coherent;

ALTER TABLE photon_data
ADD CONSTRAINT chk_attenuation_without_coherent
CHECK (
    mass_attenuation_without_coherent_cm2_g IS NULL
    OR mass_attenuation_without_coherent_cm2_g >= 0
);

-- ------------------------------------------------------------
-- 6. CREATE IMPORT LOG
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS photon_import_log (
    import_id BIGSERIAL PRIMARY KEY,

    source_id UUID REFERENCES data_sources(source_id),

    source_name VARCHAR(100) NOT NULL,

    material_type VARCHAR(30) NOT NULL
        CHECK (material_type IN ('element', 'compound', 'mixture')),

    element_id SMALLINT REFERENCES elements(element_id),

    material_id UUID REFERENCES materials(material_id),

    imported_records INTEGER DEFAULT 0,

    rejected_records INTEGER DEFAULT 0,

    source_version VARCHAR(50),

    import_status VARCHAR(30) DEFAULT 'pending'
        CHECK (
            import_status IN (
                'pending',
                'completed',
                'failed',
                'partially_completed'
            )
        ),

    error_message TEXT,

    imported_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_photon_import_source
ON photon_import_log(source_id);

CREATE INDEX IF NOT EXISTS idx_photon_import_status
ON photon_import_log(import_status);

-- ------------------------------------------------------------
-- 7. CREATE DATA VALIDATION VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW photon_data_quality AS
SELECT
    p.photon_data_id,
    p.photon_energy_keV,
    p.mass_attenuation_cm2_g,

    p.photoelectric_cm2_g,
    p.incoherent_cm2_g,
    p.coherent_cm2_g,

    p.pair_nuclear_cm2_g,
    p.pair_electron_cm2_g,

    p.data_status,

    CASE
        WHEN p.mass_attenuation_cm2_g IS NULL
            THEN 'MISSING_TOTAL'

        WHEN p.photoelectric_cm2_g IS NULL
            OR p.incoherent_cm2_g IS NULL
            OR p.coherent_cm2_g IS NULL
            OR p.pair_nuclear_cm2_g IS NULL
            OR p.pair_electron_cm2_g IS NULL
            THEN 'INCOMPLETE_COMPONENTS'

        ELSE 'READY_FOR_VALIDATION'
    END AS quality_status

FROM photon_data AS p;

-- ------------------------------------------------------------
-- 8. DATABASE VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (
    version_number,
    description,
    release_date
)
SELECT
    '0.9',
    'NIST XCOM import infrastructure and data validation',
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1
    FROM database_versions
    WHERE version_number = '0.9'
);

COMMIT;

-- ------------------------------------------------------------
-- 9. VERIFICATION
-- ------------------------------------------------------------

SELECT
    column_name,
    data_type
FROM information_schema.columns
WHERE table_name = 'photon_data'
ORDER BY ordinal_position;

SELECT *
FROM photon_data_quality
LIMIT 10;

SELECT *
FROM photon_import_log
ORDER BY imported_at DESC;
