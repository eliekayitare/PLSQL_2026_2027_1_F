SET SERVEROUTPUT ON;

/* =====================================================================
   LIBRARY PRACTICE SET - SQL RECAP AND PL/SQL
   Author : Karuranga Davy Karl   |   ID : 29197

/* =====================================================================
   SECTION 1 - SQL RECAP
   ===================================================================== */

-- 1A. One row per branch: head-count, monthly pay bill, average pay,
--     plus how many book titles each branch holds (scalar subquery).
SELECT b.branch_name,
       b.city,
       COUNT(s.staff_id)                    AS staff_count,
       NVL(SUM(s.monthly_pay), 0)           AS monthly_pay_bill,
       NVL(ROUND(AVG(s.monthly_pay), 2), 0) AS avg_pay,
       (SELECT COUNT(*)
          FROM books bk
         WHERE bk.branch_id = b.branch_id)  AS titles_held
FROM   branches b
LEFT JOIN staff s ON s.branch_id = b.branch_id
GROUP  BY b.branch_id, b.branch_name, b.city
ORDER  BY monthly_pay_bill DESC;

-- 1B. Which branches spend more on salaries in a year (12 x monthly bill)
--     than their yearly budget allows? HAVING filters after grouping.
SELECT b.branch_name,
       b.annual_budget,
       SUM(s.monthly_pay) * 12                   AS yearly_pay_cost,
       SUM(s.monthly_pay) * 12 - b.annual_budget AS amount_over
FROM   branches b
JOIN   staff s ON s.branch_id = b.branch_id
GROUP  BY b.branch_name, b.annual_budget
HAVING SUM(s.monthly_pay) * 12 > b.annual_budget;


/* =====================================================================
   SECTION 2 - VARIABLES AND DBMS_OUTPUT
   ===================================================================== */

-- 2A. Plain variables. A PL/SQL BOOLEAN cannot be concatenated directly,
--     so a CASE converts it to text before printing.
DECLARE
  v_title       VARCHAR2(50) := 'Clean Code';
  v_loan_days   NUMBER       := 21;
  v_start_date  DATE         := DATE '2025-03-01';
  v_long_loan   BOOLEAN;
BEGIN
  v_long_loan := (v_loan_days > 14);

  DBMS_OUTPUT.PUT_LINE('Book        : ' || v_title);
  DBMS_OUTPUT.PUT_LINE('Loan days   : ' || v_loan_days);
  DBMS_OUTPUT.PUT_LINE('Starts on   : ' || TO_CHAR(v_start_date, 'DD-Mon-YYYY'));
  DBMS_OUTPUT.PUT_LINE('Due back on : ' || TO_CHAR(v_start_date + v_loan_days, 'DD-Mon-YYYY'));
  DBMS_OUTPUT.PUT_LINE('Long loan?  : ' || CASE WHEN v_long_loan THEN 'Yes' ELSE 'No' END);
END;
/

-- 2B. Anchored types (%TYPE) follow the column definition, so the code
--     keeps working if a column size changes later.
DECLARE
  v_title  books.title%TYPE;
  v_author books.author%TYPE;
  v_pages  books.pages%TYPE;
  v_copies books.copies_total%TYPE;
BEGIN
  SELECT title, author, pages, copies_total
    INTO v_title, v_author, v_pages, v_copies
    FROM books
   WHERE book_id = 103;

  DBMS_OUTPUT.PUT_LINE(v_title || ' by ' || v_author);
  DBMS_OUTPUT.PUT_LINE('Pages: ' || v_pages || ' | Copies owned: ' || v_copies);

  IF v_copies <= 2 THEN
    DBMS_OUTPUT.PUT_LINE('Note: very few copies, consider buying more.');
  END IF;
END;
/
