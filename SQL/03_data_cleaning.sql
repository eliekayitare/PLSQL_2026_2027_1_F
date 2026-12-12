
====================================================
PROJECT: RWANDA LIBRARY LINK
PROJECT TITLE: A CENTRALIZED INTER-LIBRARY RESOURCE
               SHARING SYSTEM

STUDENT NAME: NIYOYITA Larissa Daniella
STUDENT ID:   29556

COURSE PROJECT: DATABASE DEVELOPMENT
====================================================


```sql
/*
====================================================
03. DATA CLEANING AND VALIDATION
PROJECT: RWANDA LIBRARY LINK
STUDENT: NIYOYITA Larissa Daniella
STUDENT ID: 29556
====================================================
*/

-- 1. PL/SQL procedure for cleaning raw book records

CREATE OR REPLACE PROCEDURE CLEAN_BOOKS_DATA AS
    v_rating NUMBER;
    v_pages NUMBER;
    v_ratings_count NUMBER;
    v_reviews_count NUMBER;
    v_error_message VARCHAR2(500);

BEGIN
    FOR rec IN (
        SELECT *
        FROM RAW_BOOKS_STAGING
        WHERE processing_status = 'PENDING'
    )
    LOOP
        BEGIN
            IF rec.source_book_id IS NULL THEN
                RAISE_APPLICATION_ERROR(-20001, 'Missing book ID');

            ELSIF rec.title IS NULL OR TRIM(rec.title) IS NULL THEN
                RAISE_APPLICATION_ERROR(-20002, 'Missing book title');
            END IF;

            v_rating := TO_NUMBER(rec.average_rating);
            v_pages := TO_NUMBER(rec.num_pages);
            v_ratings_count := TO_NUMBER(rec.ratings_count);
            v_reviews_count := TO_NUMBER(rec.text_reviews_count);

            IF v_rating < 0 OR v_rating > 5 THEN
                RAISE_APPLICATION_ERROR(-20003, 'Invalid average rating');

            ELSIF v_pages <= 0 THEN
                RAISE_APPLICATION_ERROR(-20004, 'Invalid page count');

            ELSIF v_ratings_count < 0 OR v_reviews_count < 0 THEN
                RAISE_APPLICATION_ERROR(-20005, 'Invalid review or rating count');
            END IF;

            UPDATE RAW_BOOKS_STAGING
            SET processing_status = 'ACCEPTED'
            WHERE staging_id = rec.staging_id;

        EXCEPTION
            WHEN OTHERS THEN
                v_error_message := SQLERRM;

                UPDATE RAW_BOOKS_STAGING
                SET processing_status = 'REJECTED',
                    rejection_reason = v_error_message
                WHERE staging_id = rec.staging_id;
        END;
    END LOOP;

    COMMIT;
END;
/

-- 2. Execute the cleaning procedure

BEGIN
    CLEAN_BOOKS_DATA;
END;
/

-- 3. Check accepted and rejected records

SELECT processing_status, COUNT(*) AS total_records
FROM RAW_BOOKS_STAGING
GROUP BY processing_status;

-- 4. View rejected records and their reasons

SELECT
    source_book_id,
    title,
    processing_status,
    rejection_reason
FROM RAW_BOOKS_STAGING
WHERE processing_status = 'REJECTED';

-- 5. Test rejection handling using an invalid record
-- This is test data, NOT part of the original Goodreads dataset.

INSERT INTO RAW_BOOKS_STAGING (
    import_id,
    source_book_id,
    title,
    average_rating,
    num_pages,
    ratings_count,
    text_reviews_count,
    processing_status
)
VALUES (
    1,
    NULL,
    'TEST INVALID BOOK',
    '4.5',
    '200',
    '100',
    '10',
    'PENDING'
);

COMMIT;

-- Process the test record

BEGIN
    CLEAN_BOOKS_DATA;
END;
/

-- Verify that the invalid record was rejected

SELECT title, processing_status, rejection_reason
FROM RAW_BOOKS_STAGING
WHERE processing_status = 'REJECTED';
```