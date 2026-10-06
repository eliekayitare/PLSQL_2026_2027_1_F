# PL/SQL Assignment 2

- **Student 1:** Elysee Hirwa (29058)
- **Student 2:** Mark Rwabuneza (28750)
- **Database:** Oracle Database 21c XE (XEPDB1)
- **Tool:** Oracle SQL Developer (VS Code extension)


### Required Tools to run the project
- Oracle Database (XE instance with pluggable database `XEPDB1`)
- SQL Client:
  - **Visual Studio Code** with the **Oracle Developer Tools for VS Code (SQL and PL/SQL)** extension, OR
  - **Oracle SQL Developer (Desktop)**

### Connection Parameters
- **Hostname:** `localhost`
- **Port:** `1521`
- **Service Name:** `XEPDB1`
- **Username:** `lecturer`
- **Password:** `AUCA2025`

---

### Step 1: Running the Assignment Script

#### Option A: Inside Visual Studio Code
1. Open the project folder in VS Code.
2. Ensure the Oracle Database Extension is connected to `XEPDB1` as user `lecturer`.
3. Open `Assignment3/29058_28750_assignment3.sql`.
4. Run queries selectively via `Ctrl + Enter` (Windows/Linux) or `Cmd + Enter` (macOS) to view live results in the Results Grid.

#### Option B: Inside Oracle SQL Developer
1. Launch SQL Developer and connect using the `lecturer_xepdb1` profile.
2. Select **File > Open** and load the `.sql` script.
3. Highlight any query block and press `Ctrl + Enter`.
4. To run all tasks continuously as a batch script, press `F5` (**Run Script**).

#### TASK A2: Why this approach runs one query per course
Because the FOR loop iterates sequentially through course IDs, it must execute two separate SELECT statements inside the loop body for each iteration: one to fetch course data from COURSES and another to count matching rows in ENROLLMENTS. This results in multiple round-trips and context switches between the PL/SQL runtime and the SQL engine. A cursor FOR loop based on a single query joining COURSES and ENROLLMENTS would do the same work far more efficiently by retrieving all courses and aggregated counts in one execution.
