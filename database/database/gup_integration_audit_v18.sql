
-- ============================================================
-- G-UP v1.8
-- SCIENTIFIC DATABASE INTEGRATION AUDIT
-- Purpose: Inspect schema compatibility and missing objects
-- Target: PostgreSQL
-- Schema: public
-- This file does not modify scientific data.
-- ============================================================

-- 1. EXPECTED TABLES
CREATE OR REPLACE VIEW public.gup_expected_tables_v18 AS
SELECT table_name
FROM (
    VALUES
        ('data_sources'),
        ('elements'),
        ('materials'),
        ('material_composition'),
        ('photon_data'),
        ('simulation_runs'),
        ('simulation_results'),
        ('experimental_data'),
        ('database_versions'),
        ('isotopes'),
        ('photon_import_log'),
        ('xcom_import_batches'),
        ('xcom_staging'),
        ('material_categories'),
        ('material_constituents'),
        ('element_property_data'),
        ('shielding_scenarios')
) AS expected(table_name);


-- 2. TABLE EXISTENCE AUDIT
CREATE OR REPLACE VIEW public.gup_table_audit_v18 AS
SELECT
    e.table_name,
    CASE
        WHEN t.table_name IS NULL THEN 'MISSING'
        ELSE 'PRESENT'
    END AS audit_status
FROM public.gup_expected_tables_v18 e
LEFT JOIN information_schema.tables t
    ON t.table_schema = 'public'
   AND t.table_name = e.table_name
   AND t.table_type = 'BASE TABLE';


-- 3. CRITICAL COLUMN EXPECTATIONS
CREATE OR REPLACE VIEW public.gup_expected_columns_v18 AS
SELECT table_name, column_name
FROM (
    VALUES
        ('elements', 'element_id'),
        ('elements', 'atomic_number'),
        ('elements', 'symbol'),
        ('elements', 'name'),

        ('data_sources', 'source_id'),

        ('materials', 'material_id'),

        ('photon_data', 'element_id'),
        ('photon_data', 'material_id'),
        ('photon_data', 'photon_energy_keV'),
        ('photon_data', 'mass_attenuation_cm2_g'),
        ('photon_data', 'source_id'),
        ('photon_data', 'dataset_version'),
        ('photon_data', 'data_status'),
        ('photon_data', 'uncertainty_percent'),
        ('photon_data', 'mass_attenuation_without_coherent_cm2_g'),

        ('isotopes', 'isotope_id'),
        ('isotopes', 'element_id'),
        ('isotopes', 'mass_number'),

        ('material_constituents', 'material_id')
) AS expected(table_name, column_name);


-- 4. COLUMN EXISTENCE AUDIT
CREATE OR REPLACE VIEW public.gup_column_audit_v18 AS
SELECT
    e.table_name,
    e.column_name,
    CASE
        WHEN c.column_name IS NULL THEN 'MISSING'
        ELSE 'PRESENT'
    END AS audit_status,
    c.data_type,
    c.is_nullable
FROM public.gup_expected_columns_v18 e
LEFT JOIN information_schema.columns c
    ON c.table_schema = 'public'
   AND c.table_name = e.table_name
   AND c.column_name = e.column_name;


-- 5. DATABASE OBJECT INVENTORY
CREATE OR REPLACE VIEW public.gup_object_inventory_v18 AS
SELECT
    n.nspname AS schema_name,
    c.relname AS object_name,
    CASE c.relkind
        WHEN 'r' THEN 'TABLE'
        WHEN 'p' THEN 'PARTITIONED TABLE'
        WHEN 'v' THEN 'VIEW'
        WHEN 'm' THEN 'MATERIALIZED VIEW'
        WHEN 'S' THEN 'SEQUENCE'
        ELSE c.relkind::text
    END AS object_type
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n
    ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'p', 'v', 'm', 'S');


-- 6. CONSTRAINT INVENTORY
CREATE OR REPLACE VIEW public.gup_constraint_inventory_v18 AS
SELECT
    n.nspname AS schema_name,
    t.relname AS table_name,
    con.conname AS constraint_name,
    CASE con.contype
        WHEN 'p' THEN 'PRIMARY KEY'
        WHEN 'f' THEN 'FOREIGN KEY'
        WHEN 'u' THEN 'UNIQUE'
        WHEN 'c' THEN 'CHECK'
        WHEN 'x' THEN 'EXCLUSION'
        ELSE con.contype::text
    END AS constraint_type,
    pg_catalog.pg_get_constraintdef(con.oid) AS definition
FROM pg_catalog.pg_constraint con
JOIN pg_catalog.pg_class t
    ON t.oid = con.conrelid
JOIN pg_catalog.pg_namespace n
    ON n.oid = t.relnamespace
WHERE n.nspname = 'public';


-- 7. INDEX INVENTORY
CREATE OR REPLACE VIEW public.gup_index_inventory_v18 AS
SELECT
    schemaname AS schema_name,
    tablename AS table_name,
    indexname AS index_name,
    indexdef AS index_definition
FROM pg_catalog.pg_indexes
WHERE schemaname = 'public';


-- 8. AUDIT SUMMARY
CREATE OR REPLACE VIEW public.gup_integration_summary_v18 AS
SELECT
    'EXPECTED TABLES' AS audit_category,
    COUNT(*) AS total_items,
    COUNT(*) FILTER (
        WHERE audit_status = 'PRESENT'
    ) AS present_items,
    COUNT(*) FILTER (
        WHERE audit_status = 'MISSING'
    ) AS missing_items
FROM public.gup_table_audit_v18

UNION ALL

SELECT
    'CRITICAL COLUMNS',
    COUNT(*),
    COUNT(*) FILTER (
        WHERE audit_status = 'PRESENT'
    ),
    COUNT(*) FILTER (
        WHERE audit_status = 'MISSING'
    )
FROM public.gup_column_audit_v18;


-- 9. FINAL AUDIT STATUS
CREATE OR REPLACE VIEW public.gup_integration_status_v18 AS
SELECT
    CASE
        WHEN EXISTS (
            SELECT 1
            FROM public.gup_table_audit_v18
            WHERE audit_status = 'MISSING'
        )
        OR EXISTS (
            SELECT 1
            FROM public.gup_column_audit_v18
            WHERE audit_status = 'MISSING'
        )
        THEN 'REVIEW REQUIRED'
        ELSE 'STRUCTURAL CHECK PASSED'
    END AS integration_status,
    CURRENT_TIMESTAMP AS audit_created_at;


-- ============================================================
-- END OF G-UP v1.8
-- ============================================================
