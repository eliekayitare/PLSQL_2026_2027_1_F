-- stg_iucn_lookup: raw answers from the GBIF API. pkg_protected moves the protected ones
-- (categories flagged is_protected = 'Y' in iucn_categories) into protected_species.
CREATE TABLE stg_iucn_lookup (
  species_id      NUMBER PRIMARY KEY REFERENCES species(species_id),
  scientific_name VARCHAR2(400),
  match_type      VARCHAR2(20),
  confidence      NUMBER,
  usage_key       NUMBER,
  iucn_code       VARCHAR2(5),
  iucn_category   VARCHAR2(40),
  checked_at      TIMESTAMP DEFAULT SYSTIMESTAMP
);

CREATE OR REPLACE PACKAGE pkg_protected AS
  PROCEDURE load_protected(p_username IN VARCHAR2);
END pkg_protected;
/
CREATE OR REPLACE PACKAGE BODY pkg_protected AS
  -- load_protected: Data Admin only. Adds species whose IUCN category is flagged protected
  -- to protected_species. Accepts EXACT name matches, or FUZZY matches with confidence >= 95.
  PROCEDURE load_protected(p_username IN VARCHAR2) IS
    l_n NUMBER;
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_admin);
    INSERT INTO protected_species (species_id, category_code, assessment_year, source_note)
    SELECT l.species_id, l.iucn_code, NULL, 'IUCN Red List via GBIF API'
      FROM stg_iucn_lookup l
      JOIN iucn_categories c ON c.category_code = l.iucn_code AND c.is_protected = 'Y'
     WHERE (l.match_type = 'EXACT' OR (l.match_type = 'FUZZY' AND l.confidence >= 95))
       AND NOT EXISTS (SELECT 1 FROM protected_species p WHERE p.species_id = l.species_id);
    l_n := SQL%ROWCOUNT;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('protected species added: ' || l_n);
  EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
  END load_protected;
END pkg_protected;
/
SELECT name, type, line, text FROM user_errors;  