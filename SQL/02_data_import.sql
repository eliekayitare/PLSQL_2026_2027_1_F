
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
02. DATA IMPORT
Source: Goodreads Books Dataset (books.csv)
Student: NIYOYITA Larissa Daniella
ID: 29556
====================================================
/*

-- 1. Record the beginning of the dataset import

INSERT INTO DATA_IMPORT_LOGS (
    file_name,
    total_records,
    accepted_records,
    rejected_records,
    cleaning_details,
    import_status
)
VALUES (
    'books.csv',
    0,
    0,
    0,
    'Original Goodreads dataset. Raw import pending.',
    'STARTED'
);

COMMIT;


-- 2. Create temporary import table

CREATE TABLE BOOKS_CSV_TEMP (
    bookID VARCHAR2(50),
    title VARCHAR2(500),
    authors VARCHAR2(500),
    average_rating VARCHAR2(50),
    isbn VARCHAR2(30),
    isbn13 VARCHAR2(30),
    language_code VARCHAR2(30),
    num_pages VARCHAR2(50),
    ratings_count VARCHAR2(50),
    text_reviews_count VARCHAR2(50),
    publication_date VARCHAR2(50),
    publisher VARCHAR2(300)
);


-- 3. Transfer imported CSV records into raw staging

INSERT INTO RAW_BOOKS_STAGING (
    import_id,
    source_book_id,
    title
)
SELECT
    1,
    bookID,
    title
FROM BOOKS_CSV_TEMP;

COMMIT;


-- 4. Verify imported and staged records

SELECT COUNT(*) AS imported_records
FROM BOOKS_CSV_TEMP;

SELECT COUNT(*) AS staged_records
FROM RAW_BOOKS_STAGING;
```