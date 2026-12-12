INSERT INTO app_users (full_name, email, role_id)
  SELECT 'System Admin', 'admin@airq.rw', role_id FROM roles WHERE role_name = 'ADMIN';
INSERT INTO app_users (full_name, email, role_id)
  SELECT 'Aline Mukamana', 'aline.analyst@airq.rw', role_id FROM roles WHERE role_name = 'ANALYST';
INSERT INTO app_users (full_name, email, role_id)
  SELECT 'Jean Habimana', 'jean.officer@airq.rw', role_id FROM roles WHERE role_name = 'HEALTH_OFFICER';
INSERT INTO app_users (full_name, email, role_id)
  SELECT 'Grace Uwase', 'grace.officer@airq.rw', role_id FROM roles WHERE role_name = 'HEALTH_OFFICER';
INSERT INTO app_users (full_name, email, role_id, is_sensitive)
  SELECT 'Patrick Niyonzima', 'patrick@airq.rw', role_id, 'Y' FROM roles WHERE role_name = 'CITIZEN';
INSERT INTO app_users (full_name, email, role_id)
  SELECT 'Diane Ingabire', 'diane@airq.rw', role_id FROM roles WHERE role_name = 'CITIZEN';
INSERT INTO app_users (full_name, email, role_id, is_active)
  SELECT 'Old Account', 'old.account@airq.rw', role_id, 'N' FROM roles WHERE role_name = 'CITIZEN';


INSERT INTO officer_districts (user_id, district_id)
  SELECT u.user_id, d.district_id
  FROM   app_users u, districts d
  WHERE  u.email = 'jean.officer@airq.rw'
  AND    d.district_name IN ('Nyarugenge', 'Gasabo', 'Kicukiro');

INSERT INTO officer_districts (user_id, district_id)
  SELECT u.user_id, d.district_id
  FROM   app_users u, districts d
  WHERE  u.email = 'grace.officer@airq.rw'
  AND    d.district_name IN ('Rubavu', 'Nyabihu', 'Rusizi');

COMMIT;





SELECT u.user_id, u.full_name, r.role_name, u.is_active, u.is_sensitive
FROM   app_users u JOIN roles r ON r.role_id = u.role_id
ORDER  BY u.user_id;