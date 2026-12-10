-- =====================================================
-- FILE   : 02_external_table.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: lets Oracle read owid_co2.csv from C:\oracle_data
-- Run as : LECTURER (after 00_admin_setup.sql has created CO2_DIR)
-- =====================================================




CREATE TABLE external_owid_co2 (
    country         VARCHAR2(100),   
    year            VARCHAR2(20),    
    iso_code        VARCHAR2(20),    
    population      VARCHAR2(50),
    gdp             VARCHAR2(50),
    co2             VARCHAR2(50),
    co2_per_capita  VARCHAR2(50),
    oil_co2         VARCHAR2(50),
    gas_co2         VARCHAR2(50),
    cement_co2      VARCHAR2(50),
    methane         VARCHAR2(50),
    total_ghg       VARCHAR2(50)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER                    
    DEFAULT DIRECTORY co2_dir            
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY 0x'0A'       
        SKIP 1                            
        FIELDS TERMINATED BY ','          
        MISSING FIELD VALUES ARE NULL     
        (
            country, "YEAR", iso_code, population,
            gdp, cement_co2, cement_co2_per_capita, co2,
            co2_growth_abs, co2_growth_prct, co2_including_luc, co2_including_luc_growth_abs,
            co2_including_luc_growth_prct, co2_including_luc_per_capita, co2_including_luc_per_gdp, co2_including_luc_per_unit_energy,
            co2_per_capita, co2_per_gdp, co2_per_unit_energy, coal_co2,
            coal_co2_per_capita, consumption_co2, consumption_co2_per_capita, consumption_co2_per_gdp,
            cumulative_cement_co2, cumulative_co2, cumulative_co2_including_luc, cumulative_coal_co2,
            cumulative_flaring_co2, cumulative_gas_co2, cumulative_luc_co2, cumulative_oil_co2,
            cumulative_other_co2, energy_per_capita, energy_per_gdp, flaring_co2,
            flaring_co2_per_capita, gas_co2, gas_co2_per_capita, ghg_excluding_lucf_per_capita,
            ghg_per_capita, land_use_change_co2, land_use_change_co2_per_capita, methane,
            methane_per_capita, nitrous_oxide, nitrous_oxide_per_capita, oil_co2,
            oil_co2_per_capita, other_co2_per_capita, other_industry_co2, share_global_cement_co2,
            share_global_co2, share_global_co2_including_luc, share_global_coal_co2, share_global_cumulative_cement_co2,
            share_global_cumulative_co2, share_global_cumulative_co2_including_luc, share_global_cumulative_coal_co2, share_global_cumulative_flaring_co2,
            share_global_cumulative_gas_co2, share_global_cumulative_luc_co2, share_global_cumulative_oil_co2, share_global_cumulative_other_co2,
            share_global_flaring_co2, share_global_gas_co2, share_global_luc_co2, share_global_oil_co2,
            share_global_other_co2, share_of_temperature_change_from_ghg, temperature_change_from_ch4, temperature_change_from_co2,
            temperature_change_from_ghg, temperature_change_from_n2o, total_energy_supply, total_ghg,
            total_ghg_excluding_lucf, trade_co2, trade_co2_share
        )
    )
    LOCATION ('owid_co2.csv')             
)
REJECT LIMIT UNLIMITED;                   


SELECT COUNT(*) FROM external_owid_co2;


SELECT external_owid_co2.country, external_owid_co2.year,
       external_owid_co2.co2, external_owid_co2.oil_co2, external_owid_co2.gas_co2
FROM external_owid_co2
WHERE external_owid_co2.country = 'Rwanda'
ORDER BY external_owid_co2.year DESC
FETCH FIRST 3 ROWS ONLY;