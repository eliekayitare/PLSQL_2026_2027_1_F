//1.List tables and row count 

SELECT table_name, num_rows, status
FROM user_tables
ORDER BY table_name;

//2.show constraints

SELECT c.table_name, c.constraint_name, c.constraint_type, cols.column_name
FROM user_constraints c
JOIN user_cons_columns cols ON c.constraint_name = cols.constraint_name
WHERE c.table_name NOT LIKE 'BIN$%'
ORDER BY c.table_name, c.constraint_type;

SELECT table_name, constraint_name, constraint_type, r_constraint_name
FROM user_constraints
WHERE table_name NOT LIKE 'BIN$%'
ORDER BY table_name, constraint_type;