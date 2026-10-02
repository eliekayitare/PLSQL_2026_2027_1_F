# Assignment 2

- **Student:** Hirwa Elysee
- **Student ID:** 29058
- **Branch:** 29058_hirwa_elysee_assignment2
- **Course:** Database Development with PL/SQL (INSY 8311)

---

## Prerequisites

Before running anything, make sure you have:
* Oracle Database 21c XE installed and running locally
* The pluggable database `XEPDB1` mounted and accessible
* Oracle SQL Developer or VS Code (with the Oracle SQL Developer extension)
* Starter tables created and populated using the script from the course starter PDF
  * `STUDENTS`
  * `COURSES`
  * `ENROLLMENTS`
  * `EMPLOYEES`
  * `DEPARTMENTS`

---

## Database Connection

Open SQL Developer or VS Code and connect with these details:

| Field | Value |
| :--- | :--- |
| **Host** | `localhost` |
| **Port** | `1521` |
| **Service Name** | `XEPDB1` |
| **Username** | `lecturer` |
| **Password** | `AUCA2025` |

Test the connection first, then connect[cite: 4].

---

## How to Run

1. Open `29058_hirwa_elysee_assignment2.sql` in SQL Developer or VS Code.
2. Ensure your active connection is pointing to `XEPDB1` under the `lecturer` user.
3. Make sure server output is enabled by running:
   ```sql
   SET SERVEROUTPUT ON;