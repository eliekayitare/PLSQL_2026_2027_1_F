# RWANDA LIBRARY LINK
## Database Tables Documentation

### 1. Database Overview

The Rwanda Library Link database will be implemented using Oracle Database 21c Express Edition.

The final database design consists of exactly 12 main tables.

### 2. Table Descriptions

| No. | Table Name | Description |
|---:|---|---|
| 1 | LIBRARIES | Stores information about participating libraries. |
| 2 | BRANCHES | Stores branches belonging to participating libraries. |
| 3 | USERS | Stores readers, librarians, and administrators. |
| 4 | BOOKS | Stores cleaned bibliographic information about books. |
| 5 | BOOK_COPIES | Tracks physical copies and their availability at branches. |
| 6 | LOAN_REQUESTS | Stores readers' borrowing requests and decisions. |
| 7 | BORROWING_POLICIES | Stores borrowing terms established by participating branches. |
| 8 | LOANS | Records approved borrowing transactions, due dates, and returns. |
| 9 | TRANSFERS | Tracks movement of book copies between branches. |
| 10 | ACTIVITY_LOGS | Records important user and system activities. |
| 11 | DATA_IMPORT_LOGS | Records dataset imports and cleaning statistics. |
| 12 | RAW_BOOKS_STAGING | Preserves original book records before cleaning. |

### 3. Primary Keys

Each table has a primary key that uniquely identifies its records:

- LIBRARIES: library_id
- BRANCHES: branch_id
- USERS: user_id
- BOOKS: book_id
- BOOK_COPIES: copy_id
- LOAN_REQUESTS: request_id
- BORROWING_POLICIES: policy_id
- LOANS: loan_id
- TRANSFERS: transfer_id
- ACTIVITY_LOGS: log_id
- DATA_IMPORT_LOGS: import_id
- RAW_BOOKS_STAGING: staging_id

### 4. Foreign Key Relationships

- BRANCHES references LIBRARIES.
- USERS references BRANCHES.
- BOOKS references DATA_IMPORT_LOGS through import_id.
- BOOK_COPIES references BOOKS and BRANCHES.
- LOAN_REQUESTS references USERS, BOOK_COPIES, and BRANCHES. It also references USERS through decision_by.
- BORROWING_POLICIES references BRANCHES.
- LOANS references LOAN_REQUESTS, BOOK_COPIES, and BORROWING_POLICIES.
- TRANSFERS references LOAN_REQUESTS, BOOK_COPIES, BRANCHES, and USERS.
- ACTIVITY_LOGS references USERS.
- RAW_BOOKS_STAGING references DATA_IMPORT_LOGS.

### 5. Database Design Considerations

**Data Integrity:** Primary keys, foreign keys, unique constraints, and validation constraints will maintain accurate relationships.

**Data Separation:** BOOKS stores cleaned bibliographic information, while RAW_BOOKS_STAGING preserves original imported records.

**Library Independence:** BORROWING_POLICIES allows participating libraries to maintain their own borrowing terms.

**Inventory Management:** BOOK_COPIES tracks individual physical copies separately from book titles.

### 6. Temporary Import Table

`BOOKS_CSV_TEMP` may be used as a temporary helper during CSV imports. It is not included in the final 12-table database design.

### 7. Conclusion

The 12-table structure provides the foundation for managing library information, book catalogues, inventory, borrowing activities, transfers, and data processing.