-- =====================================================
-- G-UP: Gamma Unified Platform
-- Database Update v0.6
-- Heavy Element Reference Densities
-- Source: NIST XCOM
-- Unit: g/cm3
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
    'NIST XCOM Table 1',
    'NIST',
    'X-Ray Mass Attenuation Coefficients',
    'https://physics.nist.gov/PhysRefData/XrayMassCoef/tab1.html',
    'Reference densities used in NIST evaluations'
WHERE NOT EXISTS (
    SELECT 1
    FROM data_sources
    WHERE source_name = 'NIST XCOM Table 1'
);

-- =====================================================
-- ELEMENT DENSITIES: Z = 47-83
-- =====================================================

UPDATE elements AS e
SET
    density_g_cm3 = v.density,
    density_phase = v.phase,
    density_status = 'reference',
    density_temperature_K = NULL,
    updated_at = CURRENT_TIMESTAMP
FROM (
    VALUES
        (47, 10.500, 'solid'),
        (48, 8.650, 'solid'),
        (49, 7.310, 'solid'),
        (50, 7.310, 'solid'),
        (51, 6.691, 'solid'),
        (52, 6.240, 'solid'),
        (53, 4.930, 'solid'),
        (54, 0.005485, 'gas'),
        (55, 1.873, 'solid'),
        (56, 3.500, 'solid'),
        (57, 6.154, 'solid'),
        (58, 6.657, 'solid'),
        (59, 6.710, 'solid'),
        (60, 6.900, 'solid'),
        (61, 7.220, 'solid'),
        (62, 7.460, 'solid'),
        (63, 5.243, 'solid'),
        (64, 7.900, 'solid'),
        (65, 8.229, 'solid'),
        (66, 8.550, 'solid'),
        (67, 8.795, 'solid'),
        (68, 9.066, 'solid'),
        (69, 9.321, 'solid'),
        (70, 6.730, 'solid'),
        (71, 9.840, 'solid'),
        (72, 13.310, 'solid'),
        (73, 16.650, 'solid'),
        (74, 19.300, 'solid'),
        (75, 21.020, 'solid'),
        (76, 22.570, 'solid'),
        (77, 22.420, 'solid'),
        (78, 21.450, 'solid'),
        (79, 19.320, 'solid'),
        (80, 13.550, 'liquid'),
        (81, 11.720, 'solid'),
        (82, 11.350, 'solid'),
        (83, 9.747, 'solid')
) AS v(atomic_number, density, phase)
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
WHERE atomic_number BETWEEN 47 AND 83
ORDER BY atomic_number;
