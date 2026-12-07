-- 1. Districts & Provinces
INSERT INTO province_district (district_name, province_name) VALUES ('Gasabo', 'Kigali City');
INSERT INTO province_district (district_name, province_name) VALUES ('Nyarugenge', 'Kigali City');
INSERT INTO province_district (district_name, province_name) VALUES ('Huye', 'Southern Province');
INSERT INTO province_district (district_name, province_name) VALUES ('Rubavu', 'Western Province');
INSERT INTO province_district (district_name, province_name) VALUES ('Musanze', 'Northern Province');

-- 2. Stadiums
INSERT INTO stadium (stadium_name, district_id, max_capacity) VALUES ('Amahoro Stadium', 1, 45000);
INSERT INTO stadium (stadium_name, district_id, max_capacity) VALUES ('Kigali Pelé Stadium', 2, 22000);
INSERT INTO stadium (stadium_name, district_id, max_capacity) VALUES ('Huye Stadium', 3, 10000);
INSERT INTO stadium (stadium_name, district_id, max_capacity) VALUES ('Umuganda Stadium', 4, 5000);
INSERT INTO stadium (stadium_name, district_id, max_capacity) VALUES ('Ubworoherane Stadium', 5, 4000);

-- 3. Rwandan Clubs
INSERT INTO clubs (stadium_id, club_name, division) VALUES (1, 'APR FC', 'PREMIER_LEAGUE');
INSERT INTO clubs (stadium_id, club_name, division) VALUES (1, 'Rayon Sports FC', 'PREMIER_LEAGUE');
INSERT INTO clubs (stadium_id, club_name, division) VALUES (2, 'Police FC', 'PREMIER_LEAGUE');
INSERT INTO clubs (stadium_id, club_name, division) VALUES (2, 'AS Kigali', 'PREMIER_LEAGUE');
INSERT INTO clubs (stadium_id, club_name, division) VALUES (3, 'Mukura Victory Sports', 'PREMIER_LEAGUE');
INSERT INTO clubs (stadium_id, club_name, division) VALUES (4, 'Marines FC', 'PREMIER_LEAGUE');
INSERT INTO clubs (stadium_id, club_name, division) VALUES (5, 'Musanze FC', 'PREMIER_LEAGUE');

-- 4. Season
INSERT INTO seasons (season_code, start_date, end_date)
VALUES ('2026/2027', DATE '2026-08-15', DATE '2027-05-30');

-- 5. System Users (3 roles + 1 inactive account for testing)
INSERT INTO system_users (username, password_hash, role, status) VALUES ('ferwafa_admin', 'hash_admin', 'ADMIN', 'ACTIVE');
INSERT INTO system_users (username, password_hash, role, status) VALUES ('club_officer', 'hash_officer', 'OFFICER', 'ACTIVE');
INSERT INTO system_users (username, password_hash, role, status) VALUES ('kigali_citizen', 'hash_citizen', 'CITIZEN', 'ACTIVE');
INSERT INTO system_users (username, password_hash, role, status) VALUES ('blocked_user', 'hash_old', 'OFFICER', 'INACTIVE');

COMMIT;