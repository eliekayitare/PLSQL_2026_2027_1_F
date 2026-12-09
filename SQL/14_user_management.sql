INSERT INTO roles (role_name, description)
VALUES ('ADMIN', 'Full system administration access');

INSERT INTO roles (role_name, description)
VALUES ('HOUSEHOLD_USER', 'Can view household consumption and bills');

INSERT INTO roles (role_name, description)
VALUES ('ANALYST', 'Can view consumption analytics and predictions');

COMMIT;


-- ADMIN permissions
INSERT INTO role_permissions (role_id, permission_name, description)
SELECT role_id, 'MANAGE_USERS', 'Create and manage system users'
FROM roles WHERE role_name = 'ADMIN';

INSERT INTO role_permissions (role_id, permission_name, description)
SELECT role_id, 'MANAGE_DATA', 'Manage electricity readings and records'
FROM roles WHERE role_name = 'ADMIN';

INSERT INTO role_permissions (role_id, permission_name, description)
SELECT role_id, 'VIEW_REPORTS', 'Access all system reports'
FROM roles WHERE role_name = 'ADMIN';


-- HOUSEHOLD_USER permissions
INSERT INTO role_permissions (role_id, permission_name, description)
SELECT role_id, 'VIEW_CONSUMPTION', 'View household electricity consumption'
FROM roles WHERE role_name = 'HOUSEHOLD_USER';

INSERT INTO role_permissions (role_id, permission_name, description)
SELECT role_id, 'VIEW_BILLS', 'View household electricity bills'
FROM roles WHERE role_name = 'HOUSEHOLD_USER';


-- ANALYST permissions
INSERT INTO role_permissions (role_id, permission_name, description)
SELECT role_id, 'VIEW_ANALYTICS', 'Access consumption analytics'
FROM roles WHERE role_name = 'ANALYST';

INSERT INTO role_permissions (role_id, permission_name, description)
SELECT role_id, 'VIEW_PREDICTIONS', 'Access consumption predictions'
FROM roles WHERE role_name = 'ANALYST';

COMMIT;

DESC users;

ALTER TABLE users DROP COLUMN password_hash;
DESC users;



-- Administrator
INSERT INTO users (
    role_id, username, email, account_status
)
SELECT
    role_id,
    'admin',
    'admin@heccms.com',
    'ACTIVE'
FROM roles
WHERE role_name = 'ADMIN';


-- Household user
INSERT INTO users (
    household_id, role_id, username, email, account_status
)
SELECT
    1,
    role_id,
    'household_user',
    'household@heccms.com',
    'ACTIVE'
FROM roles
WHERE role_name = 'HOUSEHOLD_USER';


-- Analyst
INSERT INTO users (
    role_id, username, email, account_status
)
SELECT
    role_id,
    'analyst',
    'analyst@heccms.com',
    'ACTIVE'
FROM roles
WHERE role_name = 'ANALYST';

COMMIT;

SELECT
    u.user_id,
    u.username,
    r.role_name,
    u.account_status
FROM users u
JOIN roles r ON u.role_id = r.role_id
ORDER BY u.user_id;



CREATE OR REPLACE VIEW vw_user_permissions AS
SELECT
    u.user_id,
    u.username,
    r.role_name,
    rp.permission_name,
    rp.description AS permission_description
FROM users u
JOIN roles r
    ON u.role_id = r.role_id
JOIN role_permissions rp
    ON r.role_id = rp.role_id;


SELECT *
FROM vw_user_permissions
ORDER BY username, permission_name;

SELECT
    u.user_id,
    u.username,
    r.role_name,
    COUNT(rp.permission_id) AS total_permissions
FROM users u
JOIN roles r
    ON u.role_id = r.role_id
LEFT JOIN role_permissions rp
    ON r.role_id = rp.role_id
GROUP BY
    u.user_id,
    u.username,
    r.role_name
ORDER BY u.user_id;


INSERT INTO role_permissions (role_id, permission_name, description)
SELECT r.role_id, 'MANAGE_USERS', 'Create and manage system users'
FROM roles r
WHERE r.role_name = 'ADMIN'
AND NOT EXISTS (
    SELECT 1 FROM role_permissions p
    WHERE p.role_id = r.role_id
    AND p.permission_name = 'MANAGE_USERS'
);

INSERT INTO role_permissions (role_id, permission_name, description)
SELECT r.role_id, 'MANAGE_DATA', 'Manage electricity readings and records'
FROM roles r
WHERE r.role_name = 'ADMIN'
AND NOT EXISTS (
    SELECT 1 FROM role_permissions p
    WHERE p.role_id = r.role_id
    AND p.permission_name = 'MANAGE_DATA'
);

INSERT INTO role_permissions (role_id, permission_name, description)
SELECT r.role_id, 'VIEW_REPORTS', 'Access all system reports'
FROM roles r
WHERE r.role_name = 'ADMIN'
AND NOT EXISTS (
    SELECT 1 FROM role_permissions p
    WHERE p.role_id = r.role_id
    AND p.permission_name = 'VIEW_REPORTS'
);

COMMIT;

SELECT *
FROM vw_user_permissions
ORDER BY username, permission_name;