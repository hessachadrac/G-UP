
-- =====================================================
-- G-UP: Gamma Unified Platform
-- Initial Scientific Database Schema
-- Version: 0.1
-- Database: PostgreSQL
-- =====================================================

CREATE TABLE data_sources (
    source_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_name TEXT NOT NULL,
    authors TEXT,
    publication_year INTEGER,
    doi TEXT,
    source_url TEXT,
    license TEXT,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 1. Periodic table: 118 elements
CREATE TABLE elements (
    atomic_number INTEGER PRIMARY KEY
        CHECK (atomic_number BETWEEN 1 AND 118),
    symbol VARCHAR(3) UNIQUE NOT NULL,
    element_name TEXT NOT NULL,
    atomic_weight NUMERIC(12,6),
    density_g_cm3 NUMERIC(16,8),
    notes TEXT
);

-- 2. Materials database
CREATE TABLE materials (
    material_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    material_name TEXT NOT NULL,
    chemical_formula TEXT,
    material_type TEXT NOT NULL,
    density_g_cm3 NUMERIC(16,8),
    description TEXT,
    source_id BIGINT REFERENCES data_sources(source_id),
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 3. Material elemental composition
CREATE TABLE material_composition (
    composition_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    material_id BIGINT NOT NULL
        REFERENCES materials(material_id) ON DELETE CASCADE,
    atomic_number INTEGER NOT NULL
        REFERENCES elements(atomic_number),
    mass_fraction NUMERIC(18,12) NOT NULL
        CHECK (mass_fraction >= 0 AND mass_fraction <= 1),
    UNIQUE(material_id, atomic_number)
);

-- 4. Photon interaction data
CREATE TABLE photon_data (
    photon_data_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    element_atomic_number INTEGER
        REFERENCES elements(atomic_number),

    material_id BIGINT
        REFERENCES materials(material_id),

    energy_eV NUMERIC(22,8) NOT NULL
        CHECK (energy_eV > 0),

    interaction_type TEXT NOT NULL
        CHECK (interaction_type IN (
            'photoelectric',
            'compton',
            'rayleigh',
            'pair_nuclear',
            'pair_electron',
            'total'
        )),

    mass_attenuation_cm2_g NUMERIC(22,14)
        CHECK (mass_attenuation_cm2_g >= 0),

    source_id BIGINT REFERENCES data_sources(source_id),
    data_method TEXT,
    uncertainty_percent NUMERIC(12,8),

    CHECK (
        (element_atomic_number IS NOT NULL AND material_id IS NULL)
        OR
        (element_atomic_number IS NULL AND material_id IS NOT NULL)
    )
);

-- 5. Monte Carlo simulation records
CREATE TABLE simulation_runs (
    simulation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    material_id BIGINT NOT NULL
        REFERENCES materials(material_id),

    simulation_engine TEXT NOT NULL,
    engine_version TEXT,
    photon_energy_eV NUMERIC(22,8) NOT NULL,
    material_thickness_cm NUMERIC(18,10),
    particle_histories BIGINT,
    geometry_description TEXT,
    physics_model TEXT,
    statistical_uncertainty NUMERIC(12,8),
    simulation_status TEXT DEFAULT 'pending',
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 6. Simulation results
CREATE TABLE simulation_results (
    result_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    simulation_id BIGINT NOT NULL
        REFERENCES simulation_runs(simulation_id)
        ON DELETE CASCADE,

    parameter_name TEXT NOT NULL,
    parameter_value NUMERIC(24,14),
    parameter_unit TEXT,
    uncertainty NUMERIC(24,14),
    description TEXT
);

-- 7. Useful database indexes
CREATE INDEX idx_material_type
    ON materials(material_type);

CREATE INDEX idx_photon_energy
    ON photon_data(energy_eV);

CREATE INDEX idx_photon_element
    ON photon_data(element_atomic_number);

CREATE INDEX idx_photon_material
    ON photon_data(material_id);

CREATE INDEX idx_simulation_material
    ON simulation_runs(material_id);

CREATE INDEX idx_result_simulation
    ON simulation_results(simulation_id);

-- End of G-UP database schema
