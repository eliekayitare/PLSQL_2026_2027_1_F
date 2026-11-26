ALTER TABLE areas ADD (province VARCHAR2(30));

CREATE TABLE area_aliases (
  alias_name VARCHAR2(200) CONSTRAINT pk_area_aliases PRIMARY KEY,   -- stored UPPERCASE
  province   VARCHAR2(30)  NOT NULL,
  CONSTRAINT ck_alias_province CHECK (province IN
    ('KIGALI CITY','NORTHERN','SOUTHERN','EASTERN','WESTERN')),
  CONSTRAINT ck_alias_upper CHECK (alias_name = UPPER(alias_name))
);

INSERT ALL
  INTO area_aliases VALUES ('VILLE DE KIGALI','KIGALI CITY')
  INTO area_aliases VALUES ('UMUJYI WA KIGALI','KIGALI CITY')
  INTO area_aliases VALUES ('UMUJWI WA KIGALI','KIGALI CITY')
  INTO area_aliases VALUES ('KIGALI CITY','KIGALI CITY')
  INTO area_aliases VALUES ('EST','EASTERN')
  INTO area_aliases VALUES ('IBURASIRAZUBA','EASTERN')
  INTO area_aliases VALUES ('IBURASIRASUBA','EASTERN')
  INTO area_aliases VALUES ('EAST PROVINCE','EASTERN')
  INTO area_aliases VALUES ('EASTERN','EASTERN')
  INTO area_aliases VALUES ('EASTERN PROVINCE','EASTERN')
  INTO area_aliases VALUES ('ESTERN PROVINCE','EASTERN')
  INTO area_aliases VALUES ('EASTERN PROV','EASTERN')
  INTO area_aliases VALUES ('EASTERN PROV.','EASTERN')
  INTO area_aliases VALUES ('EAST','EASTERN')
  INTO area_aliases VALUES ('EST (PROVINCE)','EASTERN')
  INTO area_aliases VALUES ('BUGESERA','EASTERN')
  INTO area_aliases VALUES ('OUEST','WESTERN')
  INTO area_aliases VALUES ('IBURENGERAZUBA','WESTERN')
  INTO area_aliases VALUES ('WESTERN PROVINCE','WESTERN')
  INTO area_aliases VALUES ('WESTERN','WESTERN')
  INTO area_aliases VALUES ('WEST PROVINCE','WESTERN')
  INTO area_aliases VALUES ('WEST','WESTERN')
  INTO area_aliases VALUES ('WESTERN PROV- INCE','WESTERN')
  INTO area_aliases VALUES ('RUTSIRO','WESTERN')
  INTO area_aliases VALUES ('RUSIZI','WESTERN')
  INTO area_aliases VALUES ('NORD','NORTHERN')
  INTO area_aliases VALUES ('AMAJYARUGURU','NORTHERN')
  INTO area_aliases VALUES ('MAJYARUGURU','NORTHERN')
  INTO area_aliases VALUES ('NORTHERN PROVINCE','NORTHERN')
  INTO area_aliases VALUES ('NORTHERN','NORTHERN')
  INTO area_aliases VALUES ('NORTH PROVINCE','NORTHERN')
  INTO area_aliases VALUES ('NORTH','NORTHERN')
  INTO area_aliases VALUES ('BURERA','NORTHERN')
  INTO area_aliases VALUES ('GICUMBI','NORTHERN')
  INTO area_aliases VALUES ('SUD','SOUTHERN')
  INTO area_aliases VALUES ('AMAJYEPFO','SOUTHERN')
  INTO area_aliases VALUES ('AMAJVEPFO','SOUTHERN')
  INTO area_aliases VALUES ('SOUTHERN PROVINCE','SOUTHERN')
  INTO area_aliases VALUES ('SOUTHERN','SOUTHERN')
  INTO area_aliases VALUES ('SOUTHERN PROV.','SOUTHERN')
  INTO area_aliases VALUES ('GISAGARA','SOUTHERN')
  INTO area_aliases VALUES ('HUYE DISTRICT','SOUTHERN')
  INTO area_aliases VALUES ('NYANZA','SOUTHERN')
SELECT * FROM dual;
COMMIT;

CREATE OR REPLACE PACKAGE pkg_area AS
  PROCEDURE apply_mapping(p_username IN VARCHAR2);
END pkg_area;
/
CREATE OR REPLACE PACKAGE BODY pkg_area AS
  -- apply_mapping: Data Admin only. Sets areas.province from area_aliases.
  -- Blank area -> 'UNKNOWN AREA'; anything not in area_aliases -> 'UNMAPPED'.
  PROCEDURE apply_mapping(p_username IN VARCHAR2) IS
    l_n NUMBER;
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_admin);
    UPDATE areas a
       SET province = NVL((SELECT al.province FROM area_aliases al
                            WHERE al.alias_name = UPPER(TRIM(a.area_name))),
                          CASE WHEN UPPER(TRIM(a.area_name)) = 'UNKNOWN AREA'
                               THEN 'UNKNOWN AREA' ELSE 'UNMAPPED' END);
    l_n := SQL%ROWCOUNT;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('areas updated: ' || l_n);
  EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
  END apply_mapping;
END pkg_area;
/

CREATE OR REPLACE VIEW v_sightings_by_province AS
SELECT a.province, COUNT(*) sightings
  FROM sightings s JOIN areas a ON a.area_id = s.area_id
 GROUP BY a.province;

SELECT name, type, line, text FROM user_errors;   -- must be no rows