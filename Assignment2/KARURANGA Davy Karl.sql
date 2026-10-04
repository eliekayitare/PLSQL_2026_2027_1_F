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
-- 2C. %ROWTYPE grabs a whole row. Years of service use MONTHS_BETWEEN / 12
--     and TRUNC to drop the fraction.
DECLARE
  v_person staff%ROWTYPE;
  v_years  NUMBER;
BEGIN
  SELECT * INTO v_person FROM staff WHERE staff_id = 4;

  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_person.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name       : ' || v_person.first_name || ' ' || v_person.last_name);
  DBMS_OUTPUT.PUT_LINE('Role       : ' || v_person.role_title);
  DBMS_OUTPUT.PUT_LINE('Monthly pay: ' || v_person.monthly_pay);
  DBMS_OUTPUT.PUT_LINE('Hired in   : ' || EXTRACT(YEAR FROM v_person.hire_date));
  DBMS_OUTPUT.PUT_LINE('Service    : ' || v_years || ' years');
END;
/


/* =====================================================================
   SECTION 3 - CONDITIONAL LOGIC (IF / ELSIF)
   ===================================================================== */

-- 3A. Bonus eligibility check for one staff member.
DECLARE
  v_person staff%ROWTYPE;
  v_total  NUMBER;
BEGIN
  SELECT * INTO v_person FROM staff WHERE staff_id = 1;

  IF v_person.bonus_rate IS NOT NULL AND v_person.monthly_pay >= 800000 THEN
    DBMS_OUTPUT.PUT_LINE('Senior staff on the bonus scheme');
  ELSIF v_person.bonus_rate IS NOT NULL THEN
    DBMS_OUTPUT.PUT_LINE('On the bonus scheme, standard level');
  ELSIF v_person.monthly_pay >= 600000 THEN
    DBMS_OUTPUT.PUT_LINE('No bonus yet - worth reviewing');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Standard package');
  END IF;

  v_total := v_person.monthly_pay * (1 + NVL(v_person.bonus_rate, 0));
  DBMS_OUTPUT.PUT_LINE('Monthly pay incl. bonus: ' || v_total);
END;
/

-- 3B. How full is a book? Copies on loan = loans with no return date.
DECLARE
  v_book    books%ROWTYPE;
  v_on_loan NUMBER;
  v_free    NUMBER;
BEGIN
  SELECT * INTO v_book FROM books WHERE book_id = 103;

  SELECT COUNT(*) INTO v_on_loan
    FROM loans
   WHERE book_id = 103 AND returned_date IS NULL;

  v_free := v_book.copies_total - v_on_loan;

  DBMS_OUTPUT.PUT_LINE('Title      : ' || v_book.title);
  DBMS_OUTPUT.PUT_LINE('Copies     : ' || v_book.copies_total);
  DBMS_OUTPUT.PUT_LINE('Out on loan: ' || v_on_loan);
  DBMS_OUTPUT.PUT_LINE('Available  : ' || v_free);

  IF v_free = 0 THEN
    DBMS_OUTPUT.PUT_LINE('Status: none available - place a reservation');
  ELSIF v_free < v_book.copies_total * 0.5 THEN
    DBMS_OUTPUT.PUT_LINE('Status: running low');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Status: plenty of copies');
  END IF;
END;
/
-- 3C. Member age group, plus a check on when the member joined.
DECLARE
  v_member members%ROWTYPE;
  v_age    NUMBER;
BEGIN
  SELECT * INTO v_member FROM members WHERE member_id = 3;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_member.birth_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Member: ' || v_member.full_name || ' (age ' || v_age || ')');

  IF v_age < 16 THEN
    DBMS_OUTPUT.PUT_LINE('Junior card - guardian signature needed');
  ELSIF v_age < 60 THEN
    DBMS_OUTPUT.PUT_LINE('Standard adult card');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Senior card - reduced fines apply');
  END IF;

  IF EXTRACT(YEAR FROM v_member.joined_on) = 2024 THEN
    DBMS_OUTPUT.PUT_LINE('Joined in the 2024 sign-up drive');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_member.joined_on));
  END IF;
END;
/
/* =====================================================================
   SECTION 4 - CASE LOGIC
   ===================================================================== */

-- 4A. Searched CASE turns a rating into a label; nested IFs derive
--     the loan status from the due and return dates.
DECLARE
  v_rating   loans.rating%TYPE;
  v_due      loans.due_date%TYPE;
  v_returned loans.returned_date%TYPE;
  v_label    VARCHAR2(30);
  v_status   VARCHAR2(30);
BEGIN
  SELECT rating, due_date, returned_date
    INTO v_rating, v_due, v_returned
    FROM loans
   WHERE loan_id = 6;

  CASE
    WHEN v_rating IS NULL THEN v_label := 'Not rated';
    WHEN v_rating = 5     THEN v_label := 'Excellent';
    WHEN v_rating = 4     THEN v_label := 'Good';
    WHEN v_rating = 3     THEN v_label := 'Average';
    ELSE                       v_label := 'Poor';
  END CASE;

  IF v_returned IS NULL THEN
    IF v_due < TRUNC(SYSDATE) THEN
      v_status := 'Overdue';
    ELSE
      v_status := 'Still on loan';
    END IF;
  ELSE
    IF v_returned > v_due THEN
      v_status := 'Returned late';
    ELSE
      v_status := 'Returned on time';
    END IF;
  END IF;

  DBMS_OUTPUT.PUT_LINE('Rating: ' || NVL(TO_CHAR(v_rating), 'none') || ' -> ' || v_label);
  DBMS_OUTPUT.PUT_LINE('Loan status: ' || v_status);
END;
/

-- 4B. Simple CASE as a lookup (branch -> shelf zone) and a searched
--     CASE expression for the budget level.
DECLARE
  v_branch branches%ROWTYPE;
  v_zone   VARCHAR2(40);
  v_level  VARCHAR2(30);
BEGIN
  SELECT * INTO v_branch FROM branches WHERE branch_name = 'Kimironko Branch';

  v_zone := CASE v_branch.branch_name
              WHEN 'Central Library'  THEN 'ZONE-A | Main Hall'
              WHEN 'Kimironko Branch' THEN 'ZONE-B | Tech Corner'
              WHEN 'Remera Branch'    THEN 'ZONE-C | Reading Garden'
              ELSE 'ZONE-X | Unassigned'
            END;

  v_level := CASE
               WHEN v_branch.annual_budget >= 20000000 THEN 'Large budget'
               WHEN v_branch.annual_budget >= 10000000 THEN 'Medium budget'
               ELSE 'Small budget'
             END;

  DBMS_OUTPUT.PUT_LINE('Branch: ' || v_branch.branch_name);
  DBMS_OUTPUT.PUT_LINE('Zone  : ' || v_zone);
  DBMS_OUTPUT.PUT_LINE('Budget: ' || v_branch.annual_budget || ' (' || v_level || ')');
END;
/
-- 4C. Role grouping with LIKE patterns, then a promotion-review flag.
DECLARE
  v_person staff%ROWTYPE;
  v_level  NUMBER;
  v_group  VARCHAR2(30);
BEGIN
  SELECT * INTO v_person FROM staff WHERE staff_id = 6;

  CASE
    WHEN v_person.role_title LIKE '%Manager%' OR v_person.role_title LIKE '%Head%' THEN
      v_level := 1; v_group := 'Management';
    WHEN v_person.role_title LIKE '%IT%' THEN
      v_level := 2; v_group := 'Technical';
    WHEN v_person.role_title = 'Cataloguer' THEN
      v_level := 3; v_group := 'Specialist';
    ELSE
      v_level := 4; v_group := 'Front desk';
  END CASE;

  DBMS_OUTPUT.PUT_LINE(v_person.first_name || ' ' || v_person.last_name || ' - ' || v_person.role_title);
  DBMS_OUTPUT.PUT_LINE('Group: ' || v_group || ' (level ' || v_level || ')');

  IF v_level IN (2, 3) AND v_person.monthly_pay < 700000 THEN
    DBMS_OUTPUT.PUT_LINE('Flag: candidate for pay review');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Flag: none');
  END IF;
END;
/

-- 4C. Role grouping with LIKE patterns, then a promotion-review flag.
DECLARE
  v_person staff%ROWTYPE;
  v_level  NUMBER;
  v_group  VARCHAR2(30);
BEGIN
  SELECT * INTO v_person FROM staff WHERE staff_id = 6;

  CASE
    WHEN v_person.role_title LIKE '%Manager%' OR v_person.role_title LIKE '%Head%' THEN
      v_level := 1; v_group := 'Management';
    WHEN v_person.role_title LIKE '%IT%' THEN
      v_level := 2; v_group := 'Technical';
    WHEN v_person.role_title = 'Cataloguer' THEN
      v_level := 3; v_group := 'Specialist';
    ELSE
      v_level := 4; v_group := 'Front desk';
  END CASE;

  DBMS_OUTPUT.PUT_LINE(v_person.first_name || ' ' || v_person.last_name || ' - ' || v_person.role_title);
  DBMS_OUTPUT.PUT_LINE('Group: ' || v_group || ' (level ' || v_level || ')');

  IF v_level IN (2, 3) AND v_person.monthly_pay < 700000 THEN
    DBMS_OUTPUT.PUT_LINE('Flag: candidate for pay review');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Flag: none');
  END IF;
END;
/


/* =====================================================================
   SECTION 5 - LOOPS
   ===================================================================== */

-- 5A. Basic LOOP: keep adding books (starting at id 101) until the
--     combined page count reaches 1000, then EXIT.
DECLARE
  c_pages_per_hour CONSTANT NUMBER := 40;
  v_book_id     NUMBER := 101;
  v_title       books.title%TYPE;
  v_pages       books.pages%TYPE;
  v_total_pages NUMBER := 0;
  v_books_added NUMBER := 0;
BEGIN
  LOOP
    SELECT title, pages INTO v_title, v_pages
      FROM books
     WHERE book_id = v_book_id;

    v_total_pages := v_total_pages + v_pages;
    v_books_added := v_books_added + 1;

    DBMS_OUTPUT.PUT_LINE('+ ' || v_title || ' (' || v_pages || ' pp) -> running total ' || v_total_pages);

    EXIT WHEN v_total_pages >= 1000;
    v_book_id := v_book_id + 1;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Books in reading list : ' || v_books_added);
  DBMS_OUTPUT.PUT_LINE('Total pages           : ' || v_total_pages);
  DBMS_OUTPUT.PUT_LINE('Estimated reading time: ' || ROUND(v_total_pages / c_pages_per_hour, 1) || ' hours');
END;
/

-- 5B. WHILE loop over an explicit cursor with a parameter (branch id).
--     The first FETCH happens before the loop; the loop repeats while
--     the cursor still returns rows.
DECLARE
  CURSOR c_branch_staff (p_branch NUMBER) IS
    SELECT first_name, last_name, monthly_pay
      FROM staff
     WHERE branch_id = p_branch;

  v_first    staff.first_name%TYPE;
  v_last     staff.last_name%TYPE;
  v_pay      staff.monthly_pay%TYPE;

  v_count    NUMBER := 0;
  v_bill     NUMBER := 0;
  v_high     NUMBER := 0;   -- pay of 600,000 or more
  v_low      NUMBER := 0;   -- pay below 450,000
  v_top_pay  NUMBER := 0;
  v_top_name VARCHAR2(60);
BEGIN
  OPEN c_branch_staff(2);
  FETCH c_branch_staff INTO v_first, v_last, v_pay;

  WHILE c_branch_staff%FOUND LOOP
    v_count := v_count + 1;
    v_bill  := v_bill + v_pay;

    IF v_pay >= 600000 THEN
      v_high := v_high + 1;
    ELSIF v_pay < 450000 THEN
      v_low := v_low + 1;
    END IF;

    IF v_pay > v_top_pay THEN
      v_top_pay  := v_pay;
      v_top_name := v_first || ' ' || v_last;
    END IF;

    FETCH c_branch_staff INTO v_first, v_last, v_pay;
  END LOOP;
  CLOSE c_branch_staff;

  DBMS_OUTPUT.PUT_LINE('--- Kimironko Branch payroll ---');
  DBMS_OUTPUT.PUT_LINE('Staff          : ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Monthly bill   : RWF ' || TO_CHAR(v_bill, '999,999,999'));
  IF v_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average pay    : RWF ' || TO_CHAR(ROUND(v_bill / v_count, 2), '999,999,999.99'));
  END IF;
  DBMS_OUTPUT.PUT_LINE('Pay >= 600k    : ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Pay <  450k    : ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Top earner     : ' || v_top_name || ' (RWF ' || TO_CHAR(v_top_pay, '999,999') || ')');
END;
/

-- 5C. Numeric FOR loop over member ids. Each pass looks up the member,
--     counts their loans, labels them, and tallies the labels.
DECLARE
  v_name       members.full_name%TYPE;
  v_fines      members.fines_due%TYPE;
  v_loan_count NUMBER;
  v_fine_label VARCHAR2(30);
  v_activity   VARCHAR2(30);

  v_clear      NUMBER := 0;
  v_minor      NUMBER := 0;
  v_serious    NUMBER := 0;
BEGIN
  FOR v_id IN 1..6 LOOP
    SELECT full_name, fines_due
      INTO v_name, v_fines
      FROM members
     WHERE member_id = v_id;

    SELECT COUNT(*) INTO v_loan_count FROM loans WHERE member_id = v_id;

    v_fine_label := CASE
                      WHEN v_fines = 0    THEN 'Clear'
                      WHEN v_fines < 2000 THEN 'Minor fines'
                      ELSE 'Serious fines'
                    END;

    v_activity := CASE
                    WHEN v_loan_count = 0 THEN 'Inactive'
                    WHEN v_loan_count <= 2 THEN 'Occasional'
                    ELSE 'Frequent'
                  END;

    DBMS_OUTPUT.PUT_LINE('#' || v_id || ' ' || RPAD(v_name, 22) || ' | fines ' ||
                         LPAD(v_fines, 5) || ' | ' || RPAD(v_fine_label, 13) || ' | ' || v_activity);

    CASE v_fine_label
      WHEN 'Clear'         THEN v_clear   := v_clear + 1;
      WHEN 'Minor fines'   THEN v_minor   := v_minor + 1;
      WHEN 'Serious fines' THEN v_serious := v_serious + 1;
    END CASE;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Clear: ' || v_clear || ' | Minor: ' || v_minor || ' | Serious: ' || v_serious);
END;
/
/* =====================================================================
   SECTION 6 - COMBINED CHALLENGE: MEMBER ACTIVITY REPORT
   ===================================================================== */

DECLARE
  v_member       members%ROWTYPE;
  v_total_loans  NUMBER;
  v_open_loans   NUMBER;
  v_overdue      NUMBER;
  v_avg_rating   NUMBER;
  v_tenure_years NUMBER;
  v_tier         VARCHAR2(20);
  v_fine_note    VARCHAR2(60);
  v_higher_fines NUMBER := 0;   -- members who owe more than this one
BEGIN
  SELECT * INTO v_member FROM members WHERE member_id = 4;

  -- One query gathers all loan figures for the member.
  SELECT COUNT(*),
         COUNT(CASE WHEN returned_date IS NULL THEN 1 END),
         COUNT(CASE WHEN returned_date IS NULL AND due_date < TRUNC(SYSDATE) THEN 1 END),
         ROUND(AVG(rating), 1)
    INTO v_total_loans, v_open_loans, v_overdue, v_avg_rating
    FROM loans
   WHERE member_id = v_member.member_id;

  v_tenure_years := MONTHS_BETWEEN(SYSDATE, v_member.joined_on) / 12;

  IF v_tenure_years < 1 THEN
    v_tier := 'New';
  ELSIF v_tenure_years < 4 THEN
    v_tier := 'Regular';
  ELSE
    v_tier := 'Veteran';
  END IF;

  v_fine_note := CASE
                   WHEN v_member.fines_due >= 4000 THEN 'Borrowing suspended until paid'
                   WHEN v_member.fines_due > 0     THEN 'Reminder to be sent'
                   ELSE 'No action needed'
                 END;

  FOR other IN (SELECT member_id, fines_due FROM members
                 WHERE member_id <> v_member.member_id) LOOP
    IF other.fines_due > v_member.fines_due THEN
      v_higher_fines := v_higher_fines + 1;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('==========================================');
  DBMS_OUTPUT.PUT_LINE('  MEMBER ACTIVITY REPORT');
  DBMS_OUTPUT.PUT_LINE('==========================================');
  DBMS_OUTPUT.PUT_LINE('Member      : ' || v_member.full_name || ' (ID ' || v_member.member_id || ')');
  DBMS_OUTPUT.PUT_LINE('Joined      : ' || TO_CHAR(v_member.joined_on, 'DD-Mon-YYYY') ||
                       ' (' || ROUND(v_tenure_years, 1) || ' yrs, ' || v_tier || ')');
  DBMS_OUTPUT.PUT_LINE('------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Loans total : ' || v_total_loans);
  DBMS_OUTPUT.PUT_LINE('Still out   : ' || v_open_loans || ' (overdue: ' || v_overdue || ')');
  DBMS_OUTPUT.PUT_LINE('Avg rating  : ' || NVL(TO_CHAR(v_avg_rating), 'n/a'));
  DBMS_OUTPUT.PUT_LINE('------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Fines due   : RWF ' || TO_CHAR(v_member.fines_due, '999,999'));
  DBMS_OUTPUT.PUT_LINE('Action      : ' || v_fine_note);
  DBMS_OUTPUT.PUT_LINE('Owing more  : ' || v_higher_fines || ' other member(s)');
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

/* =====================================================================
   SECTION 7 - THE SAME RESULT WITH PLAIN SQL
   Section 5B needed a cursor, a loop and several counters. Pure SQL
   produces the same Kimironko figures in one statement.
   ===================================================================== */

SELECT b.branch_name,
       COUNT(*)                                          AS staff_count,
       SUM(s.monthly_pay)                                AS monthly_bill,
       ROUND(AVG(s.monthly_pay), 2)                      AS avg_pay,
       SUM(CASE WHEN s.monthly_pay >= 600000 THEN 1 ELSE 0 END) AS pay_600k_plus,
       SUM(CASE WHEN s.monthly_pay <  450000 THEN 1 ELSE 0 END) AS pay_under_450k,
       MAX(s.monthly_pay)                                AS top_pay,
       MAX(s.first_name || ' ' || s.last_name)
         KEEP (DENSE_RANK FIRST ORDER BY s.monthly_pay DESC) AS top_earner
FROM   staff s
JOIN   branches b ON b.branch_id = s.branch_id
WHERE  b.branch_name = 'Kimironko Branch'
GROUP  BY b.branch_name;


