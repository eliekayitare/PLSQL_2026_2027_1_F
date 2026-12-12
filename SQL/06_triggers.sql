
====================================================
PROJECT: RWANDA LIBRARY LINK
PROJECT TITLE: A CENTRALIZED INTER-LIBRARY RESOURCE
               SHARING SYSTEM

STUDENT NAME: NIYOYITA Larissa Daniella
STUDENT ID:   29556

COURSE PROJECT: DATABASE DEVELOPMENT
====================================================


/*
====================================================
PROJECT: RWANDA LIBRARY LINK
PROJECT TITLE: A CENTRALIZED INTER-LIBRARY RESOURCE
               SHARING SYSTEM

STUDENT NAME: NIYOYITA Larissa Daniella
STUDENT ID:   29556

COURSE PROJECT: DATABASE DEVELOPMENT
====================================================
*/

-- ================================================
-- TRIGGER 1: TRG_BOOK_INSERT_LOG
-- Purpose: Automatically records every new book
-- inserted into the BOOKS table.
-- ================================================

CREATE OR REPLACE TRIGGER TRG_BOOK_INSERT_LOG
AFTER INSERT ON BOOKS
FOR EACH ROW
BEGIN
    INSERT INTO ACTIVITY_LOGS (
        ACTION_TYPE,
        ACTION_DESCRIPTION,
        ACTION_DATE
    )
    VALUES (
        'BOOK INSERT',
        'A new book was added: ' || :NEW.TITLE,
        SYSTIMESTAMP
    );
END;
/


SELECT NAME, TEXT
FROM USER_SOURCE
WHERE TYPE = 'TRIGGER'
AND NAME IN (
    'TRG_BOOK_INSERT_LOG',
    'TRG_BLOCK_INACTIVE_LOAN',
    'TRG_MARK_COPY_BORROWED',
    'TRG_MARK_COPY_RETURNED'
)
ORDER BY NAME, LINE;