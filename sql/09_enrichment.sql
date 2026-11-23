-- =====================================================================
--  09_enrichment.sql   (run as FOOTREF - Day 3)
--  1. Merges referees whose names appear with two spellings
--  2. Referee nationalities (69 referees)
--  3. Capacities of the 23 stadiums missing from clubs.csv
--  4. Applies both through pkg_etl, then checks the result
--
--  IMPORTANT: this file contains accents (Clément, Vinčić...).
--  Before opening it: Tools > Preferences > Environment > Encoding = UTF-8
--  Sources: UEFA / FIFA referee lists and each referee's and stadium's
--  Wikipedia page. Capacities marked "approx" should be double-checked.
-- =====================================================================

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. MERGE DUPLICATE REFEREES (spelling without accents -> real name)
-- ---------------------------------------------------------------------
DECLARE
    PROCEDURE merge_referee (p_alias VARCHAR2, p_main VARCHAR2) IS
        v_main_id   NUMBER;
        v_alias_id  NUMBER;
    BEGIN
        SELECT referee_id INTO v_main_id FROM referees WHERE full_name = p_main;

        BEGIN
            SELECT referee_id INTO v_alias_id FROM referees WHERE full_name = p_alias;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN v_alias_id := NULL;   -- already merged
        END;

        IF v_alias_id IS NOT NULL THEN
            -- move his matches and cards to the real referee row
            UPDATE referee_appointments SET referee_id = v_main_id WHERE referee_id = v_alias_id;
            UPDATE referee_card_log     SET referee_id = v_main_id WHERE referee_id = v_alias_id;
            DELETE FROM referees WHERE referee_id = v_alias_id;
        END IF;

        -- remember the spelling so future loads map it automatically
        INSERT INTO referee_aliases (alias_name, referee_id)
        SELECT p_alias, v_main_id FROM dual
        WHERE  NOT EXISTS (SELECT 1 FROM referee_aliases WHERE alias_name = p_alias);

        DBMS_OUTPUT.PUT_LINE('Merged "' || p_alias || '" into "' || p_main || '"');
    END;
BEGIN
    merge_referee('Donatas Rumsas',        'Donatas Rumšas');
    merge_referee('Manfredas Lukjancukas', 'Manfredas Lukjančukas');
    COMMIT;
END;
/


-- ---------------------------------------------------------------------
-- 2. REFEREE NATIONALITIES
-- ---------------------------------------------------------------------
DELETE FROM stg_referee_country;

INSERT INTO stg_referee_country VALUES ('Slavko Vincic',                 NULL, 'Slovenia',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Istvan Kovacs',                 NULL, 'Romania',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Clément Turpin',                NULL, 'France',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Michael Oliver',                NULL, 'England',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Szymon Marciniak',              NULL, 'Poland',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Danny Makkelie',                NULL, 'Netherlands', 'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('François Letexier',             NULL, 'France',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Davide Massa',                  NULL, 'Italy',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Felix Zwayer',                  NULL, 'Germany',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('José María Sánchez Martínez',   NULL, 'Spain',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Maurizio Mariani',              NULL, 'Italy',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Daniel Siebert',                NULL, 'Germany',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Anthony Taylor',                NULL, 'England',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Jesús Gil Manzano',             NULL, 'Spain',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Glenn Nyberg',                  NULL, 'Sweden',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Espen Eskås',                   NULL, 'Norway',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('João Pinheiro',                 NULL, 'Portugal',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Sandro Schärer',                NULL, 'Switzerland', 'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Ivan Kruzliak',                 NULL, 'Slovakia',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Irfan Peljto',                  NULL, 'Bosnia-Herzegovina', 'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Serdar Gözübüyük',              NULL, 'Netherlands', 'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Benoît Bastien',                NULL, 'France',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Daniele Orsato',                NULL, 'Italy',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Marco Guida',                   NULL, 'Italy',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Tobias Stieler',                NULL, 'Germany',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Halil Umut Meler',              NULL, 'Türkiye',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Rade Obrenovic',                NULL, 'Slovenia',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Alejandro Hernández Hernández', NULL, 'Spain',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Erik Lambrechts',               NULL, 'Belgium',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Artur Soares Dias',             NULL, 'Portugal',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Srdjan Jovanovic',              NULL, 'Serbia',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Donatas Rumšas',                NULL, 'Lithuania',   'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Aliyar Agayev',                 NULL, 'Azerbaijan',  'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Radu Petrescu',                 NULL, 'Romania',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Chris Kavanagh',                NULL, 'England',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Georgi Kabakov',                NULL, 'Bulgaria',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Urs Schnyder',                  NULL, 'Switzerland', 'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Manfredas Lukjančukas',         NULL, 'Lithuania',   'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Orel Grinfeld',                 NULL, 'Israel',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Mykola Balakin',                NULL, 'Ukraine',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Nick Walsh',                    NULL, 'Scotland',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Carlos del Cerro Grande',       NULL, 'Spain',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Sven Jablonski',                NULL, 'Germany',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Mateu Lahoz',                   NULL, 'Spain',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Bartosz Frankowski',            NULL, 'Poland',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Rohit Saggi',                   NULL, 'Norway',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Nikola Dabanovic',              NULL, 'Montenegro',  'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Giorgi Kruashvili',             NULL, 'Georgia',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Andris Treimanis',              NULL, 'Latvia',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Andreas Ekberg',                NULL, 'Sweden',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Simone Sozza',                  NULL, 'Italy',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Juan Martínez Munuera',         NULL, 'Spain',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Damian Sylwestrzak',            NULL, 'Poland',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Stéphanie Frappart',            NULL, 'France',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Sebastian Gishamer',            NULL, 'Austria',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('António Nobre',                 NULL, 'Portugal',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Lawrence Visser',               NULL, 'Belgium',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Pawel Raczkowski',              NULL, 'Poland',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Marian Barbu',                  NULL, 'Romania',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('De Burgos Bengoetxea',          NULL, 'Spain',       'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Igor Pajac',                    NULL, 'Croatia',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Enea Jorgji',                   NULL, 'Albania',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Morten Krogh',                  NULL, 'Denmark',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Willie Collum',                 NULL, 'Scotland',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Horațiu Feșnic',                NULL, 'Romania',     'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Allard Lindhout',               NULL, 'Netherlands', 'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Anastasios Sidiropoulos',       NULL, 'Greece',      'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Luís Godinho',                  NULL, 'Portugal',    'UEFA referee list / Wikipedia');
INSERT INTO stg_referee_country VALUES ('Harm Osmers',                   NULL, 'Germany',     'UEFA referee list / Wikipedia');

-- use the spelling Transfermarkt already uses, so no duplicate country is created
UPDATE stg_referee_country SET country_name = 'Turkey'
WHERE  country_name = 'Türkiye'
AND    NOT EXISTS (SELECT 1 FROM countries WHERE country_name = 'Türkiye')
AND    EXISTS     (SELECT 1 FROM countries WHERE country_name = 'Turkey');

UPDATE stg_referee_country SET country_name = 'Bosnia and Herzegovina'
WHERE  country_name = 'Bosnia-Herzegovina'
AND    NOT EXISTS (SELECT 1 FROM countries WHERE country_name = 'Bosnia-Herzegovina')
AND    EXISTS     (SELECT 1 FROM countries WHERE country_name = 'Bosnia and Herzegovina');


-- ---------------------------------------------------------------------
-- 3. STADIUM CAPACITIES (only the 23 missing ones)
-- ---------------------------------------------------------------------
DELETE FROM stg_stadium_capacity;

INSERT INTO stg_stadium_capacity VALUES ('Olímpic Lluís Companys',  NULL, NULL, '55926', 'Wikipedia - Barcelona temporary home');
INSERT INTO stg_stadium_capacity VALUES ('Parken',                  NULL, NULL, '38065', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('Civitas Metropolitano',   NULL, NULL, '70692', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('Stade de Roudourou',      NULL, NULL, '18378', 'Wikipedia - Brest temporary home (approx)');
INSERT INTO stg_stadium_capacity VALUES ('Reale Arena',             NULL, NULL, '39313', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('Commerzbank Arena',       NULL, NULL, '58000', 'Wikipedia - now Deutsche Bank Park (approx)');
INSERT INTO stg_stadium_capacity VALUES ('Veltins-Arena',           NULL, NULL, '62271', 'Wikipedia - Shakhtar temporary home');
INSERT INTO stg_stadium_capacity VALUES ('Wörtherseestadion',       NULL, NULL, '29863', 'Wikipedia - Sturm Graz temporary home (approx)');
INSERT INTO stg_stadium_capacity VALUES ('NFS - Tehelné Pole',      NULL, NULL, '22500', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('Lotto Park',              NULL, NULL, '22500', 'Wikipedia - Union SG temporary home (approx)');
INSERT INTO stg_stadium_capacity VALUES ('Tofiq Bahramov Republican Stadium', NULL, NULL, '31200', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('Olympiastadion Berlin',   NULL, NULL, '74475', 'Wikipedia - Union Berlin temporary home');
INSERT INTO stg_stadium_capacity VALUES ('Stadion Miejski im. Marszałka Józefa Piłsudskiego', NULL, NULL, '31103', 'Wikipedia - Legia stadium, Shakhtar temporary home');
INSERT INTO stg_stadium_capacity VALUES ('Sammy Ofer Stadium',      NULL, NULL, '30858', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('De Bosuil',               NULL, NULL, '16649', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('Volksparkstadion',        NULL, NULL, '57000', 'Wikipedia - Shakhtar temporary home');
INSERT INTO stg_stadium_capacity VALUES ('Limassol Arena',          NULL, NULL, '10700', 'Wikipedia (approx)');
INSERT INTO stg_stadium_capacity VALUES ('Almaty Ortalyk Stadion',  NULL, NULL, '23804', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('Atatürk Olimpiyat',       NULL, NULL, '74753', 'Wikipedia - 2023 final (approx)');
INSERT INTO stg_stadium_capacity VALUES ('Wembley Stadium',         NULL, NULL, '90000', 'Wikipedia - 2024 final');
INSERT INTO stg_stadium_capacity VALUES ('Astana Arena',            NULL, NULL, '30244', 'Wikipedia');
INSERT INTO stg_stadium_capacity VALUES ('Geroskipou Municipal Stadium', NULL, NULL, '3500', 'Wikipedia (approx)');
INSERT INTO stg_stadium_capacity VALUES ('Azersun Arena',           NULL, NULL, '5800', 'Wikipedia (approx)');

COMMIT;


-- ---------------------------------------------------------------------
-- 4. APPLY THROUGH THE PACKAGE
-- ---------------------------------------------------------------------
BEGIN
    pkg_etl.apply_referee_countries;
    pkg_etl.apply_stadium_capacities;
    COMMIT;
END;
/


-- ---------------------------------------------------------------------
-- 5. CHECKS
-- ---------------------------------------------------------------------

-- must be 0 rows (if names with accents appear here, the file encoding was wrong)
SELECT full_name AS referee_without_country FROM referees WHERE country_id IS NULL;

-- must be 0 rows
SELECT stadium_name AS stadium_without_capacity FROM stadiums WHERE capacity IS NULL;

-- referees per country (69 referees, 32 countries)
SELECT c.country_name, COUNT(*) AS referees
FROM   referees r JOIN countries c ON c.country_id = r.country_id
GROUP  BY c.country_name
ORDER  BY referees DESC, c.country_name;

-- referee countries no club and no player uses (spelling check - should be few)
SELECT c.country_name AS check_spelling
FROM   countries c
WHERE  EXISTS     (SELECT 1 FROM referees r WHERE r.country_id = c.country_id)
AND    NOT EXISTS (SELECT 1 FROM clubs    x WHERE x.country_id = c.country_id)
AND    NOT EXISTS (SELECT 1 FROM players  p WHERE p.country_id = c.country_id);

-- matches with more fans than seats (fill ratio > 100%: capacity to re-check)
SELECT m.match_id, m.match_date, s.stadium_name, m.attendance, s.capacity,
       ROUND(100 * m.attendance / s.capacity, 1) AS fill_pct
FROM   matches m JOIN stadiums s ON s.stadium_id = m.stadium_id
WHERE  m.attendance > s.capacity
ORDER  BY fill_pct DESC;
