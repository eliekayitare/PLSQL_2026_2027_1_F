ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

DECLARE
  CURSOR c_locations IS
    SELECT TO_NUMBER(location_id) AS loc_id,
           TO_NUMBER(latitude)    AS lat,
           TO_NUMBER(longitude)   AS lon,
           TO_NUMBER(elevation)   AS elev
    FROM   stg_locations
    ORDER  BY TO_NUMBER(location_id);

  v_grid_id    grid_areas.grid_area_id%TYPE;
  v_first      districts.district_name%TYPE;
  v_last       districts.district_name%TYPE;
BEGIN
  SELECT district_name INTO v_first FROM districts WHERE district_id = 1;
  SELECT district_name INTO v_last  FROM districts WHERE district_id = 30;

  IF v_first <> 'Nyarugenge' OR v_last <> 'Rusizi' THEN
    RAISE_APPLICATION_ERROR(-20001,
      'District order does not match the CSV order. Check the districts table.');
  END IF;

  FOR r IN c_locations LOOP
    INSERT INTO grid_areas (grid_code, latitude, longitude, elevation_m)
    VALUES ('LOC' || LPAD(r.loc_id, 2, '0'), r.lat, r.lon, r.elev)
    RETURNING grid_area_id INTO v_grid_id;

    UPDATE districts
    SET    grid_area_id = v_grid_id
    WHERE  district_id = r.loc_id + 1;
  END LOOP;

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Grid areas created and districts linked.');
END;
/




SELECT d.district_name, g.grid_code, g.latitude, g.longitude, g.elevation_m
FROM   districts d JOIN grid_areas g ON g.grid_area_id = d.grid_area_id
ORDER  BY g.grid_code;