RUN ORDER - OUTAGE PREVENTION ADVISOR
Connection: EKDEV

1. Run the warehouse and support scripts.
2. Run all_in_one_triggers.sql.
3. Run all_in_one_procedures.sql.
4. Run all_in_one_tools.sql.
5. Run 70_pkg_console.sql.
6. Run 71_grants_step7.sql.
7. Run 46_test_triggers.sql. Expect 45 checks.
8. Run 56_test_procedures.sql. Expect 31 checks.
9. Run 66_test_tools.sql. Expect zero failed checks.
10. Run 76_test_console.sql. Expect zero failed checks.
11. Run 78_update_business_rules.sql.

Rebuild after warehouse changes:
1. Run all_in_one_triggers.sql.
2. Run all_in_one_procedures.sql.
3. Run all_in_one_tools.sql.
4. Run all_in_one_console.sql.

How to demo:
1. SET SERVEROUTPUT ON SIZE UNLIMITED.
2. Execute pkg_console.help.
3. Start a guest session.
4. Ask a place and activity question.
5. Ask for power or outage risk.
6. Contribute a nickname or correction.
7. Log in as an administrator.
8. Review pending contributions.
9. Approve or reject one contribution.
10. Edit only a scoped column and show history.
