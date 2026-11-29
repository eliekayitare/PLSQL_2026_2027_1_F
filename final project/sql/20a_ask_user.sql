-- 20a_ask_user.sql
-- A login that can only connect. WILDLIFE then grants it SELECT on the ask views.
CREATE USER ask_reader IDENTIFIED BY "<your_password>";
GRANT CREATE SESSION TO ask_reader;