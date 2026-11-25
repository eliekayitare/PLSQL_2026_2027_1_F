SET SERVEROUTPUT ON SIZE UNLIMITED

-- BLOCK A: access checks (all three must FAIL with a clear message)
BEGIN pkg_loader.load_reference('RESEARCHER1'); EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
/
BEGIN pkg_loader.run_load('RANGER1');           EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
/
BEGIN pkg_loader.reset_data('OLDADMIN');        EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
/


-- BLOCK D: load reference data (species, observers, datasets, areas)
BEGIN pkg_loader.load_reference('ADMIN1'); END;
/
SELECT (SELECT COUNT(*) FROM species)   species,
       (SELECT COUNT(*) FROM observers) observers,
       (SELECT COUNT(*) FROM datasets)  datasets,
       (SELECT COUNT(*) FROM areas)     areas
  FROM dual;

-- BLOCK E: TRIAL on the first 20,000 rows only, then look, then reset
BEGIN pkg_loader.run_load('ADMIN1', 5000, 20000); END;
/
BEGIN pkg_loader.load_report('RESEARCHER1'); END;
/
BEGIN pkg_loader.reset_data('ADMIN1'); END;
/

-- BLOCK F: the REAL load (may take several minutes; keep SQL Developer open)
BEGIN pkg_loader.run_load('ADMIN1'); END;
/
BEGIN pkg_loader.load_report('ADMIN1'); END;
/

-- BLOCK G: running it again must be refused
BEGIN pkg_loader.run_load('ADMIN1'); EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
/