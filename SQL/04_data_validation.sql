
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
04. DATA VALIDATION AND VERIFICATION
PROJECT: RWANDA LIBRARY LINK
STUDENT: NIYOYITA Larissa Daniella
STUDENT ID: 29556
====================================================
*/

-- 1. Count all raw staging records

SELECT COUNT(*) AS total_staging_records
FROM RAW_BOOKS_STAGING;


-- 2. Count accepted and rejected records

SELECT
    processing_status,
    COUNT(*) AS total_records
FROM RAW_BOOKS_STAGING
GROUP BY processing_status;


-- 3. Display rejected records and their reasons

SELECT
    staging_id,
    source_book_id,
    title,
    rejection_reason
FROM RAW_BOOKS_STAGING
WHERE processing_status = 'REJECTED';


-- 4. Verify records transferred to the final BOOKS table

SELECT COUNT(*) AS total_books
FROM BOOKS;


-- 5. Check the import log

SELECT
    import_id,
    file_name,
    total_records,
    accepted_records,
    rejected_records,
    import_status,
    cleaning_details
FROM DATA_IMPORT_LOGS;


-- 6. Check for duplicate source book IDs

SELECT
    source_book_id,
    COUNT(*) AS occurrences
FROM BOOKS
GROUP BY source_book_id
HAVING COUNT(*) > 1;


-- 7. Check for missing book titles

SELECT COUNT(*) AS missing_titles
FROM BOOKS
WHERE title IS NULL;
```