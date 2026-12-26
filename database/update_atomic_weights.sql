-- =====================================================
-- G-UP: Gamma Unified Platform
-- Database Update v0.4
-- Standard Atomic Weights
-- Source: IUPAC / CIAAW 2024
-- =====================================================

BEGIN;

INSERT INTO data_sources (
    source_name,
    organization,
    publication_title,
    publication_year,
    url,
    notes
)
SELECT
    'CIAAW 2024 abridged weights',
    'CIAAW / IUPAC',
    'Abridged Standard Atomic Weights 2024',
    2024,
    'https://www.ciaaw.org/abridged-atomic-weights.htm',
    'Abridged standard atomic weights'
WHERE NOT EXISTS (
    SELECT 1 FROM data_sources
    WHERE source_name = 'CIAAW 2024 abridged weights'
);

-- =====================================================
-- ELEMENTS 67–83
-- =====================================================

UPDATE elements AS e
SET
    standard_atomic_weight = v.weight,
    atomic_weight_basis = 'CIAAW 2024 abridged',
    updated_at = CURRENT_TIMESTAMP
FROM (
    VALUES
        (67, 164.93),
        (68, 167.26),
        (69, 168.93),
        (70, 173.05),
        (71, 174.97),
        (72, 178.49),
        (73, 180.95),
        (74, 183.84),
        (75, 186.21),
        (76, 190.23),
        (77, 192.22),
        (78, 195.08),
        (79, 196.97),
        (80, 200.59),
        (81, 204.38),
        (82, 207.20),
        (83, 208.98)
) AS v(atomic_number, weight)
WHERE e.atomic_number = v.atomic_number;

COMMIT;

-- =====================================================
-- DATABASE VERIFICATION
-- =====================================================

SELECT
    atomic_number,
    symbol,
    element_name,
    standard_atomic_weight
FROM elements
ORDER BY atomic_number;
