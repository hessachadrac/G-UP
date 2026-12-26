-- ============================================================
-- G-UP: Gamma Unified Platform
-- Energy Interpolation Engine
-- Version: 1.7
-- File: database/gup_energy_interpolation_v17.sql
-- Database: PostgreSQL
-- ============================================================


-- ------------------------------------------------------------
-- 1. INTERPOLATION MATHEMATICAL FUNCTION
-- ------------------------------------------------------------
-- Log-log interpolation for positive values.
-- Linear interpolation if either endpoint is zero.
-- No extrapolation is performed by the main functions.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION gup_interpolate_value(
    y1 NUMERIC,
    y2 NUMERIC,
    x1 NUMERIC,
    x2 NUMERIC,
    target_x NUMERIC
)
RETURNS NUMERIC
LANGUAGE SQL
IMMUTABLE
AS $$

    SELECT

    CASE

        WHEN y1 IS NULL OR y2 IS NULL
        THEN NULL

        WHEN x1 = x2
        THEN y1

        WHEN y1 > 0 AND y2 > 0
        THEN EXP(
            LN(y1)
            +
            (
                LN(y2) - LN(y1)
            )
            *
            (
                LN(target_x) - LN(x1)
            )
            /
            (
                LN(x2) - LN(x1)
            )
        )

        ELSE

            y1 +
            (y2 - y1)
            *
            (target_x - x1)
            /
            (x2 - x1)

    END;

$$;


-- ------------------------------------------------------------
-- 2. ELEMENT PHOTON DATA INTERPOLATION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION gup_interpolate_element_photon_data(

    p_element_id SMALLINT,

    p_target_energy_keV NUMERIC,

    p_source_id UUID,

    p_dataset_version VARCHAR

)

RETURNS TABLE (

    calculation_status TEXT,

    photon_energy_keV NUMERIC,

    mass_attenuation_cm2_g NUMERIC,

    mass_attenuation_without_coherent_cm2_g NUMERIC,

    photoelectric_cm2_g NUMERIC,

    incoherent_cm2_g NUMERIC,

    coherent_cm2_g NUMERIC,

    pair_nuclear_cm2_g NUMERIC,

    pair_electron_cm2_g NUMERIC

)

LANGUAGE plpgsql

AS $$

DECLARE

    low_row photon_data%ROWTYPE;

    high_row photon_data%ROWTYPE;

BEGIN

    -- Validate input parameters.

    IF p_element_id IS NULL
       OR p_target_energy_keV IS NULL
       OR p_target_energy_keV <= 0
       OR p_source_id IS NULL
       OR p_dataset_version IS NULL
    THEN

        calculation_status := 'INVALID_INPUT';

        RETURN NEXT;

        RETURN;

    END IF;


    -- Find nearest lower verified energy.

    SELECT p.*

    INTO low_row

    FROM photon_data p

    WHERE p.element_id = p_element_id

      AND p.source_id = p_source_id

      AND p.dataset_version = p_dataset_version

      AND p.data_status = 'verified'

      AND p.photon_energy_keV <= p_target_energy_keV

    ORDER BY p.photon_energy_keV DESC

    LIMIT 1;


    -- Find nearest upper verified energy.

    SELECT p.*

    INTO high_row

    FROM photon_data p

    WHERE p.element_id = p_element_id

      AND p.source_id = p_source_id

      AND p.dataset_version = p_dataset_version

      AND p.data_status = 'verified'

      AND p.photon_energy_keV >= p_target_energy_keV

    ORDER BY p.photon_energy_keV ASC

    LIMIT 1;


    -- Do not extrapolate outside the available energy range.

    IF low_row.photon_energy_keV IS NULL
       OR high_row.photon_energy_keV IS NULL
    THEN

        calculation_status := 'ENERGY_OUT_OF_RANGE';

        RETURN NEXT;

        RETURN;

    END IF;


    -- Interpolate total mass attenuation.

    mass_attenuation_cm2_g :=

        gup_interpolate_value(

            low_row.mass_attenuation_cm2_g,

            high_row.mass_attenuation_cm2_g,

            low_row.photon_energy_keV,

            high_row.photon_energy_keV,

            p_target_energy_keV

        );


    -- Interpolate mass attenuation without coherent scattering.

    mass_attenuation_without_coherent_cm2_g :=

        gup_interpolate_value(

            low_row.mass_attenuation_without_coherent_cm2_g,

            high_row.mass_attenuation_without_coherent_cm2_g,

            low_row.photon_energy_keV,

            high_row.photon_energy_keV,

            p_target_energy_keV

        );


    -- Interpolate individual interaction components.

    photoelectric_cm2_g :=

        gup_interpolate_value(

            low_row.photoelectric_cm2_g,

            high_row.photoelectric_cm2_g,

            low_row.photon_energy_keV,

            high_row.photon_energy_keV,

            p_target_energy_keV

        );


    incoherent_cm2_g :=

        gup_interpolate_value(

            low_row.incoherent_cm2_g,

            high_row.incoherent_cm2_g,

            low_row.photon_energy_keV,

            high_row.photon_energy_keV,

            p_target_energy_keV

        );


    coherent_cm2_g :=

        gup_interpolate_value(

            low_row.coherent_cm2_g,

            high_row.coherent_cm2_g,

            low_row.photon_energy_keV,

            high_row.photon_energy_keV,

            p_target_energy_keV

        );


    pair_nuclear_cm2_g :=

        gup_interpolate_value(

            low_row.pair_nuclear_cm2_g,

            high_row.pair_nuclear_cm2_g,

            low_row.photon_energy_keV,

            high_row.photon_energy_keV,

            p_target_energy_keV

        );


    pair_electron_cm2_g :=

        gup_interpolate_value(

            low_row.pair_electron_cm2_g,

            high_row.pair_electron_cm2_g,

            low_row.photon_energy_keV,

            high_row.photon_energy_keV,

            p_target_energy_keV

        );


    photon_energy_keV := p_target_energy_keV;


    calculation_status := 'INTERPOLATED';


    -- Exact energy match is reported separately.

    IF low_row.photon_energy_keV =
       high_row.photon_energy_keV
    THEN

        calculation_status := 'EXACT_DATA';

    END IF;


    RETURN NEXT;

END;

$$;


-- ------------------------------------------------------------
-- 3. MATERIAL MASS ATTENUATION INTERPOLATION
-- ------------------------------------------------------------
-- Only elemental compositions are supported.
-- All components must have verified data from the same
-- source and dataset version.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION gup_interpolate_material_attenuation(

    p_material_id INTEGER,

    p_target_energy_keV NUMERIC,

    p_source_id UUID,

    p_dataset_version VARCHAR

)

RETURNS TABLE (

    calculation_status TEXT,

    material_id INTEGER,

    photon_energy_keV NUMERIC,

    total_mass_fraction NUMERIC,

    mass_attenuation_cm2_g NUMERIC,

    component_count INTEGER

)

LANGUAGE plpgsql

AS $$

DECLARE

    component_record RECORD;

    element_result RECORD;

    total_fraction NUMERIC := 0;

    total_attenuation NUMERIC := 0;

    number_of_components INTEGER := 0;

BEGIN

    -- Validate input.

    IF p_material_id IS NULL
       OR p_target_energy_keV IS NULL
       OR p_target_energy_keV <= 0
       OR p_source_id IS NULL
       OR p_dataset_version IS NULL
    THEN

        calculation_status := 'INVALID_INPUT';

        RETURN NEXT;

        RETURN;

    END IF;


    -- Check whether the material has a composition.

    IF NOT EXISTS (

        SELECT 1

        FROM material_constituents mc

        WHERE mc.material_id = p_material_id

    )
    THEN

        calculation_status := 'NO_COMPOSITION';

        RETURN NEXT;

        RETURN;

    END IF;


    -- Reject unsupported or incomplete components.

    IF EXISTS (

        SELECT 1

        FROM material_constituents mc

        WHERE mc.material_id = p_material_id

          AND (

              mc.component_kind <> 'ELEMENT'

              OR mc.element_id IS NULL

              OR mc.mass_fraction IS NULL

          )

    )
    THEN

        calculation_status := 'UNSUPPORTED_COMPONENTS';

        RETURN NEXT;

        RETURN;

    END IF;


    -- Check total mass fraction.

    SELECT

        COUNT(*),

        SUM(mass_fraction)

    INTO

        number_of_components,

        total_fraction

    FROM material_constituents

    WHERE material_id = p_material_id;


    IF total_fraction IS NULL
       OR ABS(total_fraction - 1.0) > 0.000001
    THEN

        calculation_status := 'INVALID_MASS_FRACTIONS';

        RETURN NEXT;

        RETURN;

    END IF;


    -- Calculate each elemental contribution.

    total_attenuation := 0;


    FOR component_record IN

        SELECT

            element_id,

            SUM(mass_fraction) AS mass_fraction

        FROM material_constituents

        WHERE material_id = p_material_id

        GROUP BY element_id

    LOOP

        SELECT *

        INTO element_result

        FROM gup_interpolate_element_photon_data(

            component_record.element_id,

            p_target_energy_keV,

            p_source_id,

            p_dataset_version

        );


        IF element_result.calculation_status
           NOT IN ('INTERPOLATED', 'EXACT_DATA')
        THEN

            calculation_status := 'MISSING_ELEMENT_DATA';

            RETURN NEXT;

            RETURN;

        END IF;


        IF element_result.mass_attenuation_cm2_g IS NULL
        THEN

            calculation_status := 'MISSING_ATTENUATION_VALUE';

            RETURN NEXT;

            RETURN;

        END IF;


        total_attenuation :=

            total_attenuation +

            component_record.mass_fraction *

            element_result.mass_attenuation_cm2_g;


    END LOOP;


    -- Return calculated result.

    calculation_status := 'INTERPOLATED';

    material_id := p_material_id;

    photon_energy_keV := p_target_energy_keV;

    total_mass_fraction := total_fraction;

    mass_attenuation_cm2_g := total_attenuation;

    component_count := number_of_components;


    RETURN NEXT;

END;

$$;


-- ------------------------------------------------------------
-- 4. DATABASE VERSION
-- ------------------------------------------------------------

INSERT INTO database_versions (

    version_number,

    description

)

SELECT

    '1.7',

    'Log-log photon energy interpolation and material attenuation calculation'

WHERE NOT EXISTS (

    SELECT 1

    FROM database_versions

    WHERE version_number = '1.7'

);


-- ============================================================
-- END OF G-UP ENERGY INTERPOLATION ENGINE v1.7
-- ============================================================
