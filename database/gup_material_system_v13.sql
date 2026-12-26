-- ============================================================
-- G-UP: Gamma Unified Platform
-- Material Classification and Composition System
-- Version: 1.3
-- File: database/gup_material_system_v13.sql
-- Database: PostgreSQL
-- ============================================================


-- ------------------------------------------------------------
-- 1. MATERIAL CATEGORIES
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS material_categories (

    category_id SERIAL PRIMARY KEY,

    category_code VARCHAR(50) NOT NULL UNIQUE,

    category_name VARCHAR(150) NOT NULL,

    description TEXT,

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);


INSERT INTO material_categories
(category_code, category_name, description)
VALUES

('ELEMENT', 'Element',
 'Pure chemical elements.'),

('ISOTOPE', 'Isotope',
 'Stable and radioactive isotopes.'),

('COMPOUND', 'Chemical Compound',
 'Materials with defined chemical composition.'),

('POLYMER', 'Polymer',
 'Natural and synthetic polymer materials.'),

('NANOMATERIAL', 'Nanomaterial',
 'Materials containing nanoscale structures.'),

('NANOCOMPOSITE', 'Nanocomposite',
 'Composite materials containing nanomaterials.'),

('GLASS', 'Glass',
 'Inorganic glass and glass-based materials.'),

('CERAMIC', 'Ceramic',
 'Ceramic and advanced ceramic materials.'),

('CONCRETE', 'Concrete',
 'Concrete and cement-based materials.'),

('METAL_ALLOY', 'Metal Alloy',
 'Metallic alloys and multicomponent metals.'),

('COMPOSITE', 'Composite',
 'Multicomponent composite materials.'),

('HYBRID', 'Hybrid Material',
 'Hybrid materials combining different material classes.'),

('MULTILAYER', 'Multilayer Material',
 'Layered and multilayer shielding materials.')

ON CONFLICT (category_code) DO NOTHING;


-- ------------------------------------------------------------
-- 2. MATERIAL CATEGORY RELATIONSHIPS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS material_category_assignments (

    assignment_id BIGSERIAL PRIMARY KEY,

    material_id INTEGER NOT NULL
        REFERENCES materials(material_id)
        ON DELETE CASCADE,

    category_id INTEGER NOT NULL
        REFERENCES material_categories(category_id),

    is_primary BOOLEAN NOT NULL DEFAULT FALSE,

    assignment_notes TEXT,

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (material_id, category_id)
);


CREATE INDEX IF NOT EXISTS idx_material_category_material
ON material_category_assignments(material_id);


CREATE INDEX IF NOT EXISTS idx_material_category_category
ON material_category_assignments(category_id);


-- ------------------------------------------------------------
-- 3. CHEMICAL FORMULA AND MATERIAL IDENTIFIERS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS material_identifiers (

    identifier_id BIGSERIAL PRIMARY KEY,

    material_id INTEGER NOT NULL
        REFERENCES materials(material_id)
        ON DELETE CASCADE,

    identifier_type VARCHAR(50) NOT NULL,

    identifier_value TEXT NOT NULL,

    formula_system VARCHAR(50),

    is_primary BOOLEAN NOT NULL DEFAULT FALSE,

    source_id UUID
        REFERENCES data_sources(source_id),

    notes TEXT,

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (
        material_id,
        identifier_type,
        identifier_value
    ),

    CHECK (
        identifier_type IN (
            'CHEMICAL_FORMULA',
            'EMPIRICAL_FORMULA',
            'MOLECULAR_FORMULA',
            'POLYMER_REPEAT_UNIT',
            'MATERIAL_CODE',
            'OTHER'
        )
    )
);


CREATE INDEX IF NOT EXISTS idx_material_identifiers_material
ON material_identifiers(material_id);


-- ------------------------------------------------------------
-- 4. MATERIAL CONSTITUENTS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS material_constituents (

    constituent_id BIGSERIAL PRIMARY KEY,

    material_id INTEGER NOT NULL
        REFERENCES materials(material_id)
        ON DELETE CASCADE,

    component_kind VARCHAR(20) NOT NULL,

    element_id SMALLINT
        REFERENCES elements(element_id),

    isotope_id BIGINT
        REFERENCES isotopes(isotope_id),

    child_material_id INTEGER
        REFERENCES materials(material_id),

    mass_fraction NUMERIC(18,12),

    atomic_fraction NUMERIC(18,12),

    volume_fraction NUMERIC(18,12),

    component_role VARCHAR(100),

    source_id UUID
        REFERENCES data_sources(source_id),

    measurement_method VARCHAR(150),

    uncertainty_percent NUMERIC(12,6),

    notes TEXT,

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,

    CHECK (
        component_kind IN (
            'ELEMENT',
            'ISOTOPE',
            'MATERIAL'
        )
    ),

    CHECK (
        (
            component_kind = 'ELEMENT'
            AND element_id IS NOT NULL
            AND isotope_id IS NULL
            AND child_material_id IS NULL
        )
        OR
        (
            component_kind = 'ISOTOPE'
            AND element_id IS NULL
            AND isotope_id IS NOT NULL
            AND child_material_id IS NULL
        )
        OR
        (
            component_kind = 'MATERIAL'
            AND element_id IS NULL
            AND isotope_id IS NULL
            AND child_material_id IS NOT NULL
        )
    ),

    CHECK (
        mass_fraction IS NULL
        OR mass_fraction BETWEEN 0 AND 1
    ),

    CHECK (
        atomic_fraction IS NULL
        OR atomic_fraction BETWEEN 0 AND 1
    ),

    CHECK (
        volume_fraction IS NULL
        OR volume_fraction BETWEEN 0 AND 1
    ),

    CHECK (
        uncertainty_percent IS NULL
        OR uncertainty_percent >= 0
    ),

    CHECK (
        child_material_id IS NULL
        OR child_material_id <> material_id
    )
);


CREATE INDEX IF NOT EXISTS idx_constituents_parent
ON material_constituents(material_id);


CREATE INDEX IF NOT EXISTS idx_constituents_element
ON material_constituents(element_id);


CREATE INDEX IF NOT EXISTS idx_constituents_isotope
ON material_constituents(isotope_id);


CREATE INDEX IF NOT EXISTS idx_constituents_child_material
ON material_constituents(child_material_id);


-- ------------------------------------------------------------
-- 5. MATERIAL COMPOSITION SUMMARY
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_material_composition_summary AS

SELECT

    material_id,

    COUNT(*) AS component_count,

    COUNT(*) FILTER (
        WHERE component_kind = 'ELEMENT'
    ) AS element_component_count,

    COUNT(*) FILTER (
        WHERE component_kind = 'ISOTOPE'
    ) AS isotope_component_count,

    COUNT(*) FILTER (
        WHERE component_kind = 'MATERIAL'
    ) AS material_component_count,

    COUNT(mass_fraction) AS mass_fraction_records,

    SUM(mass_fraction) AS total_mass_fraction,

    COUNT(atomic_fraction) AS atomic_fraction_records,

    SUM(atomic_fraction) AS total_atomic_fraction,

    COUNT(volume_fraction) AS volume_fraction_records,

    SUM(volume_fraction) AS total_volume_fraction

FROM material_constituents

GROUP BY material_id;


-- ------------------------------------------------------------
-- 6. COMPOSITION QUALITY CHECK
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_material_composition_validation AS

SELECT

    material_id,

    component_count,

    total_mass_fraction,

    total_atomic_fraction,

    total_volume_fraction,

    CASE
        WHEN mass_fraction_records = 0
        THEN 'NOT_CHECKED'

        WHEN mass_fraction_records <> component_count
        THEN 'INCOMPLETE'

        WHEN ABS(total_mass_fraction - 1.0) <= 0.000001
        THEN 'VALID'

        ELSE 'REVIEW_REQUIRED'
    END AS mass_fraction_status,

    CASE
        WHEN atomic_fraction_records = 0
        THEN 'NOT_CHECKED'

        WHEN atomic_fraction_records <> component_count
        THEN 'INCOMPLETE'

        WHEN ABS(total_atomic_fraction - 1.0) <= 0.000001
        THEN 'VALID'

        ELSE 'REVIEW_REQUIRED'
    END AS atomic_fraction_status,

    CASE
        WHEN volume_fraction_records = 0
        THEN 'NOT_CHECKED'

        WHEN volume_fraction_records <> component_count
        THEN 'INCOMPLETE'

        WHEN ABS(total_volume_fraction - 1.0) <= 0.000001
        THEN 'VALID'

        ELSE 'REVIEW_REQUIRED'
    END AS volume_fraction_status

FROM gup_material_composition_summary;


-- ------------------------------------------------------------
-- 7. MATERIAL CATEGORY REPORT
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_material_category_report AS

SELECT

    m.material_id,

    m.material_name,

    c.category_code,

    c.category_name,

    a.is_primary,

    a.assignment_notes

FROM materials m

JOIN material_category_assignments a
    ON a.material_id = m.material_id

JOIN material_categories c
    ON c.category_id = a.category_id;


-- ------------------------------------------------------------
-- 8. MATERIAL COMPONENT DETAILS
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_material_component_details AS

SELECT

    mc.constituent_id,

    mc.material_id,

    mc.component_kind,

    e.symbol AS element_symbol,

    e.element_name,

    i.mass_number,

    child.material_name AS child_material_name,

    mc.mass_fraction,

    mc.atomic_fraction,

    mc.volume_fraction,

    mc.component_role,

    mc.source_id

FROM material_constituents mc

LEFT JOIN elements e
    ON e.element_id = mc.element_id

LEFT JOIN isotopes i
    ON i.isotope_id = mc.isotope_id

LEFT JOIN materials child
    ON child.material_id = mc.child_material_id;


-- ------------------------------------------------------------
-- 9. MATERIALS WITHOUT CLASSIFICATION
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW gup_unclassified_materials AS

SELECT

    m.material_id,

    m.material_name

FROM materials m

LEFT JOIN material_category_assignments a
    ON a.material_id = m.material_id

WHERE a.material_id IS NULL;


-- ------------------------------------------------------------
-- 10. DATABASE VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (
    version_number,
    description
)

SELECT

    '1.3',

    'Material classification, chemical identifiers and constituent relationships'

WHERE NOT EXISTS (

    SELECT 1

    FROM database_versions

    WHERE version_number = '1.3'
);


-- ============================================================
-- END OF G-UP MATERIAL SYSTEM v1.3
-- ============================================================
