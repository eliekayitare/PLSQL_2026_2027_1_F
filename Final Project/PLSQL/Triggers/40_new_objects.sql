SET DEFINE OFF
-- 40_new_objects.sql : settings table, sequences, new error codes, new notice (step 4)
BEGIN
  EXECUTE IMMEDIATE 'CREATE TABLE app_setting ('
    || 'setting_name VARCHAR2(60 CHAR) NOT NULL, '
    || 'setting_value NUMBER NOT NULL, '
    || 'description VARCHAR2(300 CHAR), '
    || 'CONSTRAINT pk_app_setting PRIMARY KEY (setting_name))';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_sector_alias_id START WITH 1000 INCREMENT BY 1 NOCACHE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_activity_guest START WITH 1001 INCREMENT BY 1 NOCACHE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/
MERGE INTO app_setting t
USING (SELECT 'guest_submissions_per_hour' AS setting_name, 10 AS setting_value,
              'Most contributions one visitor may send in one hour' AS description FROM dual
       UNION ALL
       SELECT 'admin_edits_per_hour', 30,
              'Most edits one administrator may make in one hour' FROM dual) s
ON (t.setting_name = s.setting_name)
WHEN MATCHED THEN UPDATE SET t.setting_value = s.setting_value, t.description = s.description
WHEN NOT MATCHED THEN INSERT (setting_name, setting_value, description)
VALUES (s.setting_name, s.setting_value, s.description);
MERGE INTO app_error t
USING (SELECT 'E016' AS error_code, 'TABLE_NOT_ALLOWED' AS error_name, 'USER' AS severity,
              'You cannot add information to that table.' AS user_message,
              'Pick one of the tables in the list.' AS hint FROM dual
       UNION ALL
       SELECT 'E017', 'COLUMN_NOT_ALLOWED', 'USER',
              'That field cannot be changed or added here.',
              'Use only the fields shown on the form.' FROM dual
       UNION ALL
       SELECT 'E018', 'VALUE_INVALID', 'USER',
              'That value is not valid for this field.',
              'Check the type, range and allowed values shown on the form.' FROM dual
       UNION ALL
       SELECT 'E019', 'TOO_MANY_SUBMISSIONS', 'USER',
              'You have sent many contributions in a short time.',
              'Please wait a while and try again.' FROM dual
       UNION ALL
       SELECT 'E020', 'CONTRIBUTION_NOT_FOUND', 'USER',
              'I could not find that contribution.',
              'Check the number and try again.' FROM dual
       UNION ALL
       SELECT 'E021', 'ALREADY_REVIEWED', 'USER',
              'That contribution has already been reviewed.',
              'No further action is needed.' FROM dual
       UNION ALL
       SELECT 'E022', 'ROW_NOT_FOUND', 'USER',
              'I could not find that record.',
              'Check the key and try again.' FROM dual
       UNION ALL
       SELECT 'E023', 'OUT_OF_SCOPE', 'USER',
              'That change is outside what an administrator may edit.',
              'Only the listed tables and fields can be edited.' FROM dual
       UNION ALL
       SELECT 'E024', 'VERIFIED_PROTECTED', 'USER',
              'That record is verified and cannot be changed directly.',
              'Send a contribution instead and an administrator will review it.' FROM dual
       UNION ALL
       SELECT 'E025', 'DUPLICATE_CONTRIBUTION', 'USER',
              'The same contribution is already waiting for review.',
              'No need to send it again.' FROM dual
       UNION ALL
       SELECT 'E026', 'HISTORY_LOCKED', 'SYSTEM',
              'The history cannot be changed.',
              'History records are permanent.' FROM dual
       UNION ALL
       SELECT 'E027', 'ADMIN_EDIT_LIMIT', 'USER',
              'The limit of administrator edits for this hour has been reached.',
              'Please try again later.' FROM dual) s
ON (t.error_code = s.error_code)
WHEN MATCHED THEN UPDATE SET t.error_name = s.error_name, t.severity = s.severity,
                             t.user_message = s.user_message, t.hint = s.hint
WHEN NOT MATCHED THEN INSERT (error_code, error_name, severity, user_message, hint)
VALUES (s.error_code, s.error_name, s.severity, s.user_message, s.hint);
MERGE INTO app_notice t
USING (SELECT 'N008' AS notice_code, 'GUEST_DATA' AS notice_name,
              'Some information used here was added by a visitor and is not verified yet.' AS message,
              'ALL' AS applies_to FROM dual) s
ON (t.notice_code = s.notice_code)
WHEN MATCHED THEN UPDATE SET t.notice_name = s.notice_name, t.message = s.message, t.applies_to = s.applies_to
WHEN NOT MATCHED THEN INSERT (notice_code, notice_name, message, applies_to)
VALUES (s.notice_code, s.notice_name, s.message, s.applies_to);
COMMIT;
SELECT error_code, error_name, severity FROM app_error WHERE error_code BETWEEN 'E016' AND 'E027' ORDER BY error_code;
SELECT setting_name, setting_value FROM app_setting ORDER BY setting_name;