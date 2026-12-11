-- Run as SYSTEM, connected to your pluggable database (FREEPDB1 or XEPDB1).

CREATE USER mindbridge IDENTIFIED BY "Mindbridge#2026"
  DEFAULT TABLESPACE users
  QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE SYNONYM
TO mindbridge;

-- The AI logs in as this user. It only ever gets SELECT on the ai_ views (granted in 07_views.sql),
-- so it cannot change data even if the model writes a bad query.
CREATE USER mb_ai_reader IDENTIFIED BY "AiReader#2026";
GRANT CREATE SESSION TO mb_ai_reader;

-- Folder that holds KaggleV2-May-2016.csv for the external table.
CREATE OR REPLACE DIRECTORY mb_data_dir AS 'C:\mindbridge_data';
GRANT READ, WRITE ON DIRECTORY mb_data_dir TO mindbridge;
