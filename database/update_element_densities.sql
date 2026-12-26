-- =====================================================
-- G-UP: Gamma Unified Platform
-- Database Update v0.5
-- Elemental Density Database
-- Source: NIST
-- =====================================================

BEGIN;

INSERT INTO data_sources (
    source_name,
    organization,
    publication_title,
    url,
    notes
)
SELECT
    'NIST SRD 71 Density',
    'NIST',
    'Electron Inelastic-Mean-Free-Path Database',
    'https://www.nist.gov/system/files/documents/srd/SRD71UsersGuideV1-2.pdf',
    'Table A.3: Elemental solids at or near room temperature'
WHERE NOT EXISTS (
    SELECT 1 FROM data_sources
    WHERE source_name = 'NIST SRD 71 Density'
);

-- =====================================================
-- ELEMENT DENSITIES (g/cm3)
-- =====================================================

UPDATE elements AS e
SET
    density_g_cm3 = v.density,
    density_phase = 'solid',
    density_status = 'reference',
    updated_at = CURRENT_TIMESTAMP
FROM (
    VALUES
        (3, 0.534),
        (4, 1.85),
        (5, 2.34),
        (11, 0.97),
        (12, 1.74),
        (13, 2.70),
        (14, 2.329),
        (16, 2.07),
        (19, 0.89),
        (20, 1.54),
        (21, 2.99),
        (22, 4.506),
        (23, 6.0),
        (24, 7.15),
        (25, 7.3),
        (26, 7.87),
        (27, 8.90),
        (28, 8.86),
        (29, 8.96),
        (30, 7.14),
        (31, 5.91),
        (32, 5.3234),
        (33, 5.75),
        (38, 2.64),
        (39, 4.47),
        (40, 6.52),
        (41, 8.57),
        (42, 10.2),
        (44, 12.1),
        (45, 12.4),
        (46, 12.0)
) AS v(atomic_number, density)
WHERE e.atomic_number = v.atomic_number;

COMMIT;

-- =====================================================
-- DATABASE VERIFICATION
-- =====================================================

SELECT
    atomic_number,
    symbol,
    element_name,
    density_g_cm3,
    density_phase
FROM elements
WHERE density_g_cm3 IS NOT NULL
ORDER BY atomic_number;
