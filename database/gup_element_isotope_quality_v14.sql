-- ============================================================
-- G-UP: Gamma Unified Platform
-- Element and Isotope Data Quality Management
-- Version: 1.4
-- File: database/gup_element_isotope_quality_v14.sql
-- Database: PostgreSQL
-- ============================================================


-- ------------------------------------------------------------
-- 1. EXTEND ISOTOPE DATA
-- ------------------------------------------------------------

ALTER TABLE isotopes
ADD COLUMN IF NOT EXISTS isotopic_mass_uncertainty_u
NUMERIC(20,12);

ALTER TABLE isotopes
ADD COLUMN IF NOT EXISTS abundance_uncertainty_percent
NUMERIC(12,8);

ALTER TABLE isotopes
ADD COLUMN IF NOT EXISTS abundance_status
VARCHAR(30);

ALTER TABLE isotopes
ADD COLUMN IF NOT EXISTS data_status
VARCHAR(30) DEFAULT 'unverified';

ALTER TABLE isotopes
ADD COLUMN IF NOT EXISTS dataset_version
VARCHAR(30);

ALTER TABLE isotopes
ADD COLUMN IF NOT EXISTS verification_notes TEXT;


-- ------------------------------------------------------------
-- 2. ELEMENT PROPERTY DATA
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS element_property_data (

    property_record_id BIGSERIAL PRIMARY KEY,

    element_id SMALLINT NOT NULL
        REFERENCES elements(element_id)
        ON DELETE CASCADE,

    property_code VARCHAR(80) NOT NULL,

    property_value NUMERIC(24,12) NOT NULL,

    unit VARCHAR(50) NOT NULL,

    temperature_K NUMERIC(16,6),

    pressure_Pa NUMERIC(20,6),

    phase VARCHAR(50),

    uncertainty_value NUMERIC(24,12),

    uncertainty_type VARCHAR(50),

    source_id UUID NOT NULL
        REFERENCES data_sources(source_id),

    measurement_method VARCHAR(150),

    data_status VARCHAR(30) NOT NULL
        DEFAULT 'unverified',

    dataset_version VARCHAR(30),

    reference_details TEXT,

    notes TEXT,

    created_at TIMESTAMPTZ
        DEFAULT CURRENT_TIMESTAMP,

    CHECK (uncertainty_value IS NULL OR uncertainty_value >= 0),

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


CREATE INDEX IF NOT EXISTS idx_element_property_element
ON element_property_data(element_id);

CREATE INDEX IF NOT EXISTS idx_element_property_code
ON element_property_data(property_code);

CREATE INDEX IF NOT EXISTS idx_element_property_source
ON element_property_data(source_id);

CREATE INDEX IF NOT EXISTS idx_element_property_version
ON element_property_data(dataset_version);


-- ------------------------------------------------------------
-- 3. ISOTOPE DATA VALIDATION
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_isotope_validation AS

SELECT

    isotope_id,

    element_id,

    mass_number,

    isomer_index,

    isotopic_mass_u,

    isotopic_mass_uncertainty_u,

    natural_abundance,

    abundance_uncertainty_percent,

    half_life_seconds,

    stability_status,

    abundance_status,

    source_id,

    data_status,

    dataset_version,

    CASE
        WHEN mass_number <= 0
        THEN 'INVALID_MASS_NUMBER'

        WHEN isotopic_mass_u IS NULL
          OR isotopic_mass_u <= 0
        THEN 'INVALID_ISOTOPIC_MASS'

        ELSE 'OK'
    END AS mass_validation,

    CASE
        WHEN isotopic_mass_uncertainty_u < 0
        THEN 'INVALID_UNCERTAINTY'

        WHEN isotopic_mass_uncertainty_u IS NULL
        THEN 'NOT_PROVIDED'

        ELSE 'OK'
    END AS mass_uncertainty_validation,

    CASE
        WHEN natural_abundance < 0
          OR natural_abundance > 1
        THEN 'INVALID_ABUNDANCE'

        WHEN natural_abundance IS NULL
        THEN 'NOT_PROVIDED'

        ELSE 'OK'
    END AS abundance_validation,

    CASE
        WHEN abundance_uncertainty_percent < 0
        THEN 'INVALID_UNCERTAINTY'

        WHEN abundance_uncertainty_percent IS NULL
        THEN 'NOT_PROVIDED'

        ELSE 'OK'
    END AS abundance_uncertainty_validation,

    CASE
        WHEN half_life_seconds < 0
        THEN 'INVALID_HALF_LIFE'

        ELSE 'OK'
    END AS half_life_validation,

    CASE
        WHEN source_id IS NULL
        THEN 'SOURCE_MISSING'

        ELSE 'OK'
    END AS source_validation

FROM isotopes;


-- ------------------------------------------------------------
-- 4. NATURAL ISOTOPIC ABUNDANCE SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_isotope_abundance_summary AS

SELECT

    element_id,

    COUNT(*) AS isotope_record_count,

    COUNT(natural_abundance) AS abundance_record_count,

    SUM(natural_abundance) AS total_natural_abundance,

    CASE

        WHEN COUNT(natural_abundance) = 0
        THEN 'NOT_AVAILABLE'

        WHEN COUNT(natural_abundance) <>
             COUNT(*)
        THEN 'INCOMPLETE'

        WHEN ABS(SUM(natural_abundance) - 1.0) <= 0.000001
        THEN 'CONSISTENT'

        ELSE 'REVIEW_REQUIRED'

    END AS abundance_status

FROM isotopes

GROUP BY element_id;


-- ------------------------------------------------------------
-- 5. ELEMENT PROPERTY VALIDATION
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_element_property_validation AS

SELECT

    property_record_id,

    element_id,

    property_code,

    property_value,

    unit,

    temperature_K,

    pressure_Pa,

    phase,

    uncertainty_value,

    uncertainty_type,

    source_id,

    data_status,

    dataset_version,

    CASE

        WHEN property_value < 0
        THEN 'NEGATIVE_VALUE_REVIEW'

        ELSE 'OK'

    END AS value_validation,

    CASE

        WHEN uncertainty_value < 0
        THEN 'INVALID_UNCERTAINTY'

        WHEN uncertainty_value IS NULL
        THEN 'NOT_PROVIDED'

        ELSE 'OK'

    END AS uncertainty_validation,

    CASE

        WHEN source_id IS NULL
        THEN 'SOURCE_MISSING'

        ELSE 'OK'

    END AS source_validation

FROM element_property_data;


-- ------------------------------------------------------------
-- 6. ISOTOPE QUALITY SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_isotope_quality_summary AS

SELECT

    COUNT(*) AS total_isotope_records,

    COUNT(*) FILTER (
        WHERE mass_validation = 'OK'
    ) AS valid_mass_records,

    COUNT(*) FILTER (
        WHERE mass_validation <> 'OK'
    ) AS invalid_mass_records,

    COUNT(*) FILTER (
        WHERE abundance_validation = 'OK'
    ) AS valid_abundance_records,

    COUNT(*) FILTER (
        WHERE abundance_validation = 'INVALID_ABUNDANCE'
    ) AS invalid_abundance_records,

    COUNT(*) FILTER (
        WHERE source_validation = 'OK'
    ) AS records_with_source,

    COUNT(*) FILTER (
        WHERE source_validation = 'SOURCE_MISSING'
    ) AS records_without_source,

    COUNT(*) FILTER (
        WHERE data_status = 'verified'
    ) AS verified_records,

    COUNT(*) FILTER (
        WHERE data_status = 'unverified'
    ) AS unverified_records

FROM gup_isotope_validation;


-- ------------------------------------------------------------
-- 7. ELEMENT PROPERTY QUALITY SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_element_property_quality_summary AS

SELECT

    property_code,

    unit,

    COUNT(*) AS total_records,

    COUNT(DISTINCT element_id) AS elements_covered,

    COUNT(*) FILTER (
        WHERE uncertainty_value IS NOT NULL
    ) AS records_with_uncertainty,

    COUNT(*) FILTER (
        WHERE source_id IS NOT NULL
    ) AS records_with_source,

    COUNT(*) FILTER (
        WHERE data_status = 'verified'
    ) AS verified_records

FROM element_property_data

GROUP BY

    property_code,

    unit;


-- ------------------------------------------------------------
-- 8. ELEMENT PROPERTY RECORDS WITHOUT VERIFIED STATUS
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_unverified_element_properties AS

SELECT *

FROM element_property_data

WHERE data_status <> 'verified';


-- ------------------------------------------------------------
-- 9. ISOTOPE RECORDS WITHOUT VERIFIED STATUS
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_unverified_isotopes AS

SELECT *

FROM isotopes

WHERE data_status IS DISTINCT FROM 'verified';


-- ------------------------------------------------------------
-- 10. DATABASE VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (
    version_number,
    description
)

SELECT

    '1.4',

    'Element and isotope provenance, uncertainty and quality management'

WHERE NOT EXISTS (

    SELECT 1

    FROM database_versions

    WHERE version_number = '1.4'
);


-- ============================================================
-- END OF G-UP ELEMENT AND ISOTOPE QUALITY SYSTEM v1.4
-- ============================================================
