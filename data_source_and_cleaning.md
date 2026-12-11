# RWANDA LIBRARY LINK
## Data Source and Data Cleaning

### 1. Data Source

The project uses the Goodreads Books dataset obtained from Kaggle.

Dataset link: https://www.kaggle.com/datasets/jealousleopard/goodreadsbooks

Filename: `books.csv`

The dataset contains approximately 11,127 book records and 12 columns.

### 2. Dataset Attributes

1. bookID
2. title
3. authors
4. average_rating
5. isbn
6. isbn13
7. language_code
8. num_pages
9. ratings_count
10. text_reviews_count
11. publication_date
12. publisher

### 3. Purpose of the Dataset

The dataset provides bibliographic information used to populate the centralized book catalogue.

It supports book identification, catalogue searches, and analytical queries.

### 4. Data Staging

Original imported records will first be stored in `RAW_BOOKS_STAGING`.

This table preserves the source values before cleaning and validation.

### 5. Data Cleaning and Validation

The project will apply the following checks:

- Identify missing or null values.
- Validate book titles and required fields.
- Check numeric fields such as ratings and page counts.
- Identify invalid or inconsistent values.
- Identify duplicate book identifiers.
- Validate publication-date values.
- Preserve valid records for processing.

### 6. Accepted and Rejected Records

Records that pass the validation rules will be marked ACCEPTED and transferred into the `BOOKS` table.

Records that fail validation will be marked REJECTED, with their rejection reasons recorded.

Original raw values will be preserved for auditing.

### 7. Import Logging

The `DATA_IMPORT_LOGS` table will record:

- Imported filename.
- Total number of records.
- Accepted records.
- Rejected records.
- Cleaning details.
- Import date.
- Import status.

### 8. Simulated Operational Data

Additional records for libraries, branches, users, physical book copies, borrowing requests, policies, loans, transfers, and activity logs will be generated for demonstration purposes.

These simulated records will remain separate from the actual Goodreads bibliographic data.

### 9. Expected Outcome

The data-processing process will demonstrate raw data preservation, data validation, cleaning, accepted and rejected records, and import statistics using Oracle SQL and PL/SQL.