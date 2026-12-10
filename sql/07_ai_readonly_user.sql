-- Project: Vehicle Safety Recall and Complaint Tracker (NHTSA)

DECLARE
  e_no_user EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_no_user, -1918);
BEGIN
  EXECUTE IMMEDIATE 'DROP USER nhtsa_ai CASCADE';
EXCEPTION
  WHEN e_no_user THEN NULL;
END;
/

CREATE USER nhtsa_ai IDENTIFIED BY "&&ai_password"
  DEFAULT TABLESPACE users QUOTA 0 ON users;

GRANT CREATE SESSION TO nhtsa_ai;

GRANT SELECT ON nhtsa_proj.v_q1_model_safety             TO nhtsa_ai;
GRANT SELECT ON nhtsa_proj.v_q2_component_by_year        TO nhtsa_ai;
GRANT SELECT ON nhtsa_proj.v_q3_early_warning            TO nhtsa_ai;
GRANT SELECT ON nhtsa_proj.v_q4_complaints_after_recall  TO nhtsa_ai;
GRANT SELECT ON nhtsa_proj.v_q5_days_to_recall           TO nhtsa_ai;
GRANT SELECT ON nhtsa_proj.v_complaints_by_month         TO nhtsa_ai;
GRANT SELECT ON nhtsa_proj.v_forecast_status             TO nhtsa_ai;

SELECT table_name, privilege FROM all_tab_privs WHERE grantee = 'NHTSA_AI' ORDER BY table_name;

SELECT table_name, privilege
FROM   dba_tab_privs
WHERE  grantee = 'NHTSA_AI'
ORDER  BY table_name;