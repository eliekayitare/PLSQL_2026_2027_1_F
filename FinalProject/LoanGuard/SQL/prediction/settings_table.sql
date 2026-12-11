-- this module contains the initialization of the 
-- settings table as well as its populaion
-- Author: JURU jean lionel

CREATE TABLE LG_LR_SETTINGS (
    SETTING_NAME  VARCHAR2(30) PRIMARY KEY,
    SETTING_VALUE VARCHAR2(4000)
);

--populating the table

INSERT INTO LG_LR_SETTINGS
VALUES ('ALGO_NAME', 'ALGO_GENERALIZED_LINEAR_MODEL');

INSERT INTO LG_LR_SETTINGS
VALUES ('PREP_AUTO', 'ON');

--the decision tree settings table
CREATE TABLE LG_DT_SETTINGS (
    SETTING_NAME  VARCHAR2(30) PRIMARY KEY,
    SETTING_VALUE VARCHAR2(4000)
);

--population of the decision tree table
INSERT INTO LG_DT_SETTINGS
VALUES ('ALGO_NAME', 'ALGO_DECISION_TREE');

INSERT INTO LG_DT_SETTINGS
VALUES ('PREP_AUTO', 'ON');

COMMIT;