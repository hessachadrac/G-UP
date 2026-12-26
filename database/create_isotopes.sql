-- =====================================================
-- G-UP: Gamma Unified Platform
-- Database v0.7 | Isotope database
-- PostgreSQL
-- =====================================================

BEGIN;

CREATE TABLE IF NOT EXISTS isotopes (
    isotope_id BIGSERIAL PRIMARY KEY,

    element_id SMALLINT NOT NULL
        REFERENCES elements(element_id),

    mass_number SMALLINT NOT NULL
        CHECK (mass_number > 0),

    isomer_index SMALLINT NOT NULL DEFAULT 0
        CHECK (isomer_index >= 0),

    isotopic_mass_u NUMERIC(20,12)
        CHECK (isotopic_mass_u > 0),

    natural_abundance NUMERIC(18,15)
        CHECK (natural_abundance BETWEEN 0 AND 1),

    half_life_seconds NUMERIC(40,15)
        CHECK (half_life_seconds > 0),

    stability_status VARCHAR(20) NOT NULL
        DEFAULT 'unknown'
        CHECK (stability_status IN (
            'stable',
            'radioactive',
            'unknown'
        )),

    source_id UUID
        REFERENCES data_sources(source_id),

    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (element_id, mass_number, isomer_index)
);

CREATE INDEX IF NOT EXISTS idx_isotopes_element
ON isotopes(element_id);

-- =====================================================
-- TEST DATA: HYDROGEN ISOTOPES
-- Natural abundance is a fraction, not a percentage.
-- =====================================================

INSERT INTO data_sources (
    source_name, organization, publication_title, url
)
SELECT
    'NIST Isotopic Composition',
    'NIST',
    'Atomic Weights and Isotopic Compositions',
    'https://physics.nist.gov/cgi-bin/Compositions/stand_alone.pl?ele=H'
WHERE NOT EXISTS (
    SELECT 1 FROM data_sources
    WHERE source_name = 'NIST Isotopic Composition'
);

INSERT INTO isotopes (
    element_id,
    mass_number,
    isotopic_mass_u,
    natural_abundance,
    source_id
)
SELECT
    e.element_id,
    v.mass_number,
    v.mass_u,
    v.abundance,
    (
        SELECT source_id
        FROM data_sources
        WHERE source_name = 'NIST Isotopic Composition'
        ORDER BY created_at
        LIMIT 1
    )
FROM elements AS e
CROSS JOIN (
    VALUES
        (1, 1.00782503223, 0.999885),
        (2, 2.01410177812, 0.000115),
        (3, 3.0160492779, NULL)
) AS v(mass_number, mass_u, abundance)
WHERE e.atomic_number = 1
ON CONFLICT (element_id, mass_number, isomer_index)
DO NOTHING;

COMMIT;

-- =====================================================
-- DATABASE VERIFICATION
-- =====================================================

SELECT
    e.symbol,
    i.mass_number,
    i.isotopic_mass_u,
    i.natural_abundance,
    i.stability_status
FROM isotopes AS i
JOIN elements AS e ON e.element_id = i.element_id
ORDER BY e.atomic_number, i.mass_number;
