-- ============================================================
-- G-UP: Gamma Unified Platform
-- Database v1.0
-- XCOM Import Staging System
-- PostgreSQL
-- ============================================================

BEGIN;

-- ------------------------------------------------------------
-- 1. IMPORT BATCHES
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS xcom_import_batches (
    batch_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    source_id UUID REFERENCES data_sources(source_id),

    batch_name VARCHAR(200) NOT NULL,
    source_version VARCHAR(50),

    energy_unit VARCHAR(10) NOT NULL DEFAULT 'keV'
        CHECK (energy_unit IN ('keV', 'MeV')),

    source_file_name TEXT,
    source_url TEXT,

    batch_status VARCHAR(30) DEFAULT 'pending'
        CHECK (batch_status IN (
            'pending',
            'validated',
            'imported',
            'failed'
        )),

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- ------------------------------------------------------------
-- 2. RAW XCOM DATA STAGING
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS xcom_staging (
    staging_id BIGSERIAL PRIMARY KEY,

    batch_id UUID NOT NULL
        REFERENCES xcom_import_batches(batch_id)
        ON DELETE CASCADE,

    element_symbol VARCHAR(3) NOT NULL,

    photon_energy NUMERIC(20,10) NOT NULL
        CHECK (photon_energy > 0),

    total_with_coherent NUMERIC(24,14),
    total_without_coherent NUMERIC(24,14),

    photoelectric NUMERIC(24,14),
    incoherent NUMERIC(24,14),
    coherent NUMERIC(24,14),

    pair_nuclear NUMERIC(24,14),
    pair_electron NUMERIC(24,14),

    raw_record TEXT,

    validation_status VARCHAR(30) DEFAULT 'pending'
        CHECK (validation_status IN (
            'pending',
            'ready',
            'rejected',
            'imported'
        )),

    validation_message TEXT,

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (batch_id, element_symbol, photon_energy)
);

CREATE INDEX IF NOT EXISTS idx_xcom_staging_batch
ON xcom_staging(batch_id);

CREATE INDEX IF NOT EXISTS idx_xcom_staging_symbol
ON xcom_staging(element_symbol);

-- ------------------------------------------------------------
-- 3. VALIDATION VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW xcom_staging_validation AS
SELECT
    s.staging_id,
    s.batch_id,
    s.element_symbol,
    s.photon_energy,

    s.total_with_coherent,
    s.total_without_coherent,

    s.photoelectric,
    s.incoherent,
    s.coherent,
    s.pair_nuclear,
    s.pair_electron,

    CASE
        WHEN e.element_id IS NULL
            THEN 'UNKNOWN_ELEMENT'

        WHEN s.total_with_coherent IS NULL
            THEN 'MISSING_TOTAL'

        WHEN s.photoelectric IS NULL
            OR s.incoherent IS NULL
            OR s.coherent IS NULL
            OR s.pair_nuclear IS NULL
            OR s.pair_electron IS NULL
            THEN 'INCOMPLETE_DATA'

        ELSE 'READY_FOR_REVIEW'
    END AS validation_result

FROM xcom_staging s
LEFT JOIN elements e
    ON UPPER(e.symbol) = UPPER(s.element_symbol);

-- ------------------------------------------------------------
-- 4. IMPORT APPROVED RECORDS
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION import_xcom_batch(
    p_batch_id UUID
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    inserted_count INTEGER;
BEGIN

    INSERT INTO photon_data (
        element_id,
        photon_energy_keV,
        mass_attenuation_cm2_g,
        mass_attenuation_without_coherent_cm2_g,
        photoelectric_cm2_g,
        incoherent_cm2_g,
        coherent_cm2_g,
        pair_nuclear_cm2_g,
        pair_electron_cm2_g,
        source_id,
        dataset_version,
        source_version,
        data_status,
        source_table,
        import_date
    )
    SELECT
        e.element_id,

        CASE
            WHEN b.energy_unit = 'MeV'
                THEN s.photon_energy * 1000
            ELSE s.photon_energy
        END,

        s.total_with_coherent,
        s.total_without_coherent,

        s.photoelectric,
        s.incoherent,
        s.coherent,
        s.pair_nuclear,
        s.pair_electron,

        b.source_id,
        b.source_version,
        b.source_version,

        'unverified',
        'NIST XCOM',
        CURRENT_TIMESTAMP

    FROM xcom_staging s

    JOIN elements e
        ON UPPER(e.symbol) = UPPER(s.element_symbol)

    JOIN xcom_import_batches b
        ON b.batch_id = s.batch_id

    WHERE s.batch_id = p_batch_id
      AND s.validation_status = 'ready'
      AND s.total_with_coherent IS NOT NULL

    ON CONFLICT DO NOTHING;

    GET DIAGNOSTICS inserted_count = ROW_COUNT;

    UPDATE xcom_staging
    SET validation_status = 'imported'
    WHERE batch_id = p_batch_id
      AND validation_status = 'ready';

    UPDATE xcom_import_batches
    SET batch_status = 'imported'
    WHERE batch_id = p_batch_id;

    RETURN inserted_count;
END;
$$;

-- ------------------------------------------------------------
-- 5. DATABASE VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (
    version_number,
    description,
    release_date
)
SELECT
    '1.0',
    'XCOM staging and controlled import infrastructure',
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM database_versions
    WHERE version_number = '1.0'
);

COMMIT;

-- ------------------------------------------------------------
-- 6. VERIFICATION
-- ------------------------------------------------------------

SELECT *
FROM xcom_staging_validation
LIMIT 20;

SELECT *
FROM xcom_import_batches
ORDER BY created_at DESC;
