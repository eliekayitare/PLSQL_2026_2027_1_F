-- 1. Seed Rwandan Players across the 7 clubs
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (1, '1199880011223344', 'Mugisha Gilbert', DATE '1998-07-18', 'ACTIVE');
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (1, '1199980022334455', 'Niyonzima Olivier', DATE '1999-01-12', 'ACTIVE');
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (2, '1199780033445566', 'Muhire Kevin', DATE '1997-10-17', 'ACTIVE');
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (2, '1200080044556677', 'Irakoze Jean Paul', DATE '2000-04-22', 'ACTIVE');
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (3, '1199680055667788', 'Hakizimana Muhadjiri', DATE '1996-08-13', 'ACTIVE');
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (4, '1199980066778899', 'Tuyisenge Jacques', DATE '1999-09-22', 'ACTIVE');
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (5, '1200180077889900', 'Nshimiyimana Imran', DATE '2001-03-05', 'ACTIVE');
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (6, '1200280088990011', 'Bizimana Djihad', DATE '2002-12-12', 'ACTIVE');
INSERT INTO player (club_id, national_id, full_name, date_of_birth, status) VALUES (7, '1200080099001122', 'Manzi Thierry', DATE '2000-07-12', 'ACTIVE');

-- 2. Seed Rwandan Premier League Matches (Season 1: 2026/2027)
INSERT INTO matches (season_id, home_club_id, away_club_id, stadium_id, match_date, status) VALUES (1, 1, 2, 1, DATE '2026-09-05', 'SCHEDULED');
INSERT INTO matches (season_id, home_club_id, away_club_id, stadium_id, match_date, status) VALUES (1, 3, 4, 2, DATE '2026-09-06', 'SCHEDULED');
INSERT INTO matches (season_id, home_club_id, away_club_id, stadium_id, match_date, status) VALUES (1, 5, 6, 3, DATE '2026-09-12', 'SCHEDULED');
INSERT INTO matches (season_id, home_club_id, away_club_id, stadium_id, match_date, status) VALUES (1, 7, 1, 5, DATE '2026-09-13', 'SCHEDULED');
INSERT INTO matches (season_id, home_club_id, away_club_id, stadium_id, match_date, status) VALUES (1, 2, 3, 1, DATE '2026-09-19', 'SCHEDULED');

COMMIT;