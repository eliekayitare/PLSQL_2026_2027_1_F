> **Why `VARCHAR2` over `BOOLEAN`:**

> 1. **SQL Engine Compatibility:** Prior to Oracle 23ai, the SQL query engine does not recognize the PL/SQL `BOOLEAN` datatype. Attempting to call a function returning a `BOOLEAN` inside a SQL `SELECT` or `WHERE` clause raises compilation error `ORA-06552 / ORA-06553: type not supported`. Returning `VARCHAR2` allows the function to be invoked directly in standard SQL statements.

> 2. **Descriptive Diagnostics:** A boolean return only communicates success or failure (`TRUE` or `FALSE`). Returning a descriptive string (`'OK'`, `'STUDENT NOT ACTIVE'`, `'COURSE FULL'`, `'GPA TOO LOW'`) immediately informs the caller *why* the action failed so the message can be written directly to `REGISTRAR_LOG.details`.