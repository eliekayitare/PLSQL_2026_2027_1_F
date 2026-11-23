-- 01_setup_schema.sql : creates the project schema and the data directory
CREATE USER wildlife IDENTIFIED BY "<your_password>"
  DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE SYNONYM
  TO wildlife;

CREATE OR REPLACE DIRECTORY gbif_dir AS 'C:\wildlife_project\data';
GRANT READ, WRITE ON DIRECTORY gbif_dir TO wildlife;
