INSERT INTO roles (role_id, role_name, description) VALUES (1, 'DATA_ADMIN',     'Uploads sightings, manages species/protected lists and user accounts');
INSERT INTO roles (role_id, role_name, description) VALUES (2, 'RANGER_OFFICER', 'Views alerts, confirms or dismisses them, records follow-up');
INSERT INTO roles (role_id, role_name, description) VALUES (3, 'RESEARCHER',     'Read-only access to validated data and reports');

-- IUCN Red List categories. CR, EN, VU count as "protected" in this project.
INSERT INTO iucn_categories VALUES ('EX', 'Extinct',               'N');
INSERT INTO iucn_categories VALUES ('EW', 'Extinct in the Wild',   'N');
INSERT INTO iucn_categories VALUES ('CR', 'Critically Endangered', 'Y');
INSERT INTO iucn_categories VALUES ('EN', 'Endangered',            'Y');
INSERT INTO iucn_categories VALUES ('VU', 'Vulnerable',            'Y');
INSERT INTO iucn_categories VALUES ('NT', 'Near Threatened',       'N');
INSERT INTO iucn_categories VALUES ('LC', 'Least Concern',         'N');
INSERT INTO iucn_categories VALUES ('DD', 'Data Deficient',        'N');
INSERT INTO iucn_categories VALUES ('NE', 'Not Evaluated',         'N');

-- One code per business rule
INSERT INTO rejection_rules VALUES ('DATE_MISSING',    'Event date is missing or unreadable');
INSERT INTO rejection_rules VALUES ('DATE_FUTURE',     'Event date is in the future');
INSERT INTO rejection_rules VALUES ('COORD_MISSING',   'Latitude or longitude is missing');
INSERT INTO rejection_rules VALUES ('COORD_OUTSIDE',   'Coordinates fall outside Rwanda boundaries');
INSERT INTO rejection_rules VALUES ('DUPLICATE',       'Same species, location, date and observer already loaded');
INSERT INTO rejection_rules VALUES ('UNKNOWN_SPECIES', 'Species name does not match the species table');

-- Adjustable limits
INSERT INTO rule_parameters VALUES ('LAT_MIN',        '-2.84', 'Southern limit of Rwanda (approx.)');
INSERT INTO rule_parameters VALUES ('LAT_MAX',        '-1.05', 'Northern limit of Rwanda (approx.)');
INSERT INTO rule_parameters VALUES ('LON_MIN',        '28.86', 'Western limit of Rwanda (approx.)');
INSERT INTO rule_parameters VALUES ('LON_MAX',        '30.90', 'Eastern limit of Rwanda (approx.)');
INSERT INTO rule_parameters VALUES ('MIN_EVENT_YEAR', '1900',  'Earliest year accepted as a valid sighting date');

COMMIT;