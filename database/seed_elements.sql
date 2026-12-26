-- G-UP | seed_elements.sql v0.3
-- PostgreSQL. Run after schema.sql v0.3.
-- All 118 identities; abridged CIAAW 2024 weights for Z=1..66 only.
-- Remaining weights and physical properties await verification (NULL).
-- Central values are abridged, not exact masses; intervals retained where verified.
BEGIN;
INSERT INTO data_sources (source_name, organization, publication_title, publication_year, url, notes)
SELECT 'CIAAW 2024', 'CIAAW / IUPAC', 'Abridged Standard Atomic Weights 2024', 2024,
'https://ciaaw.org/abridged-atomic-weights.htm', 'Abridged weights; partial import. Verify before scientific use.'
WHERE NOT EXISTS (SELECT 1 FROM data_sources WHERE source_name = 'CIAAW 2024');
INSERT INTO elements (atomic_number, symbol, element_name, standard_atomic_weight, atomic_weight_min, atomic_weight_max, atomic_weight_basis, source_id)
SELECT v.z, v.symbol, v.name, v.weight, v.lo, v.hi, v.basis,
(SELECT source_id FROM data_sources WHERE source_name = 'CIAAW 2024' ORDER BY created_at LIMIT 1)
FROM (VALUES
(1, 'H', 'hydrogen', 1.0080::numeric, 1.00784::numeric, 1.00811::numeric, 'CIAAW 2024 abridged'::varchar),
(2, 'He', 'helium', 4.0026::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(3, 'Li', 'lithium', 6.94::numeric, 6.938::numeric, 6.997::numeric, 'CIAAW 2024 abridged'::varchar),
(4, 'Be', 'beryllium', 9.0122::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(5, 'B', 'boron', 10.81::numeric, 10.806::numeric, 10.821::numeric, 'CIAAW 2024 abridged'::varchar),
(6, 'C', 'carbon', 12.011::numeric, 12.0096::numeric, 12.0116::numeric, 'CIAAW 2024 abridged'::varchar),
(7, 'N', 'nitrogen', 14.007::numeric, 14.00643::numeric, 14.00728::numeric, 'CIAAW 2024 abridged'::varchar),
(8, 'O', 'oxygen', 15.999::numeric, 15.99903::numeric, 15.99977::numeric, 'CIAAW 2024 abridged'::varchar),
(9, 'F', 'fluorine', 18.998::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(10, 'Ne', 'neon', 20.180::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(11, 'Na', 'sodium', 22.990::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(12, 'Mg', 'magnesium', 24.305::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(13, 'Al', 'aluminium', 26.982::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(14, 'Si', 'silicon', 28.085::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(15, 'P', 'phosphorus', 30.974::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(16, 'S', 'sulfur', 32.06::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(17, 'Cl', 'chlorine', 35.45::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(18, 'Ar', 'argon', 39.95::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(19, 'K', 'potassium', 39.098::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(20, 'Ca', 'calcium', 40.078::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(21, 'Sc', 'scandium', 44.956::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
(22, 'Ti', 'titanium', 47.867::numeric, NULL::numeric, NULL::numeric, 'CIAAW 2024 abridged'::varchar),
