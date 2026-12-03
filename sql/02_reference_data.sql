SET DEFINE OFF;

-- 0. CLEAR OLD ROWS IN REVERSE DEPENDENCY ORDER
DELETE FROM AUDIT_LOG;
DELETE FROM FLIGHT_DELAYS;
DELETE FROM FLIGHT_ALERTS;
DELETE FROM DELAY_FORECASTS;
DELETE FROM FLIGHTS;
DELETE FROM REJECTED_FLIGHTS;
DELETE FROM STG_FLIGHTS;
DELETE FROM APP_USERS;
DELETE FROM AIRCRAFT;
DELETE FROM DELAY_CAUSES;
DELETE FROM CANCEL_REASONS;
DELETE FROM AIRPORTS;
DELETE FROM ROLES;
COMMIT;

-- 1. ROLES (Exact 4 Role Names from CK_ROLES_NAME)
INSERT INTO ROLES (role_id, role_name, description) VALUES (1, 'ADMIN', 'System administrator: full ETL, user management, and reporting access');
INSERT INTO ROLES (role_id, role_name, description) VALUES (2, 'AIRPORT_OFFICER', 'Airport station officer: updates flights for assigned airport only');
INSERT INTO ROLES (role_id, role_name, description) VALUES (3, 'AIRLINE_ANALYST', 'Operations analyst: read-only network delay analytics and forecasts');
INSERT INTO ROLES (role_id, role_name, description) VALUES (4, 'TRAVELLER', 'Traveler: read-only flight search and delay forecast lookup');

-- 2. AIRPORTS (All 6 columns: AIRPORT_CODE, ICAO_CODE, AIRPORT_NAME, CITY, COUNTRY, UTC_OFFSET)
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('KGL', 'HRYR', 'Kigali International Airport', 'Kigali', 'Rwanda', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('NBO', 'HKJK', 'Jomo Kenyatta International Airport', 'Nairobi', 'Kenya', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('EBB', 'HUEN', 'Entebbe International Airport', 'Entebbe', 'Uganda', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('DAR', 'HTDA', 'Julius Nyerere International Airport', 'Dar es Salaam', 'Tanzania', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('JRO', 'HTKJ', 'Kilimanjaro International Airport', 'Kilimanjaro', 'Tanzania', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('ZNZ', 'HTZA', 'Abeid Amani Karume International Airport', 'Zanzibar', 'Tanzania', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('ADD', 'HAAB', 'Bole International Airport', 'Addis Ababa', 'Ethiopia', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('JNB', 'FAOR', 'O.R. Tambo International Airport', 'Johannesburg', 'South Africa', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('CPT', 'FACT', 'Cape Town International Airport', 'Cape Town', 'South Africa', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('LOS', 'DNMM', 'Murtala Muhammed International Airport', 'Lagos', 'Nigeria', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('ABV', 'DNAA', 'Nnamdi Azikiwe International Airport', 'Abuja', 'Nigeria', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('ACC', 'DGAA', 'Kotoka International Airport', 'Accra', 'Ghana', 0);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('DKR', 'GOBD', 'Blaise Diagne International Airport', 'Dakar', 'Senegal', 0);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('ABJ', 'DIAP', 'Felix-Houphouet-Boigny International Airport', 'Abidjan', 'Cote d''Ivoire', 0);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('FIH', 'FZAA', 'N''djili International Airport', 'Kinshasa', 'DR Congo', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('BZV', 'FCBB', 'Maya-Maya Airport', 'Brazzaville', 'Congo', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('LBV', 'FOOL', 'Leon-Mba International Airport', 'Libreville', 'Gabon', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('DLA', 'FKKD', 'Douala International Airport', 'Douala', 'Cameroon', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('BJM', 'HBBA', 'Melchior Ndadaye International Airport', 'Bujumbura', 'Burundi', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('LUN', 'FLKK', 'Kenneth Kaunda International Airport', 'Lusaka', 'Zambia', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('HRE', 'FVRG', 'Robert Gabriel Mugabe International Airport', 'Harare', 'Zimbabwe', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('LLW', 'FWKI', 'Kamuzu International Airport', 'Lilongwe', 'Malawi', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('MPM', 'FQMA', 'Maputo International Airport', 'Maputo', 'Mozambique', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('JUB', 'HJJJ', 'Juba International Airport', 'Juba', 'South Sudan', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('MBA', 'HKMO', 'Moi International Airport', 'Mombasa', 'Kenya', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('CAI', 'HECA', 'Cairo International Airport', 'Cairo', 'Egypt', 2);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('CMN', 'GMMN', 'Mohammed V International Airport', 'Casablanca', 'Morocco', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('DXB', 'OMDB', 'Dubai International Airport', 'Dubai', 'UAE', 4);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('DOH', 'OTHH', 'Hamad International Airport', 'Doha', 'Qatar', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('IST', 'LTFM', 'Istanbul Airport', 'Istanbul', 'Turkey', 3);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('LHR', 'EGLL', 'Heathrow Airport', 'London', 'United Kingdom', 0);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('CDG', 'LFPG', 'Charles de Gaulle Airport', 'Paris', 'France', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('BRU', 'EBBR', 'Brussels Airport', 'Brussels', 'Belgium', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('AMS', 'EHAM', 'Amsterdam Airport Schiphol', 'Amsterdam', 'Netherlands', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('FRA', 'EDDF', 'Frankfurt Airport', 'Frankfurt', 'Germany', 1);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('BOM', 'VABB', 'Chhatrapati Shivaji Maharaj International Airport', 'Mumbai', 'India', 5.5);
INSERT INTO AIRPORTS (airport_code, icao_code, airport_name, city, country, utc_offset) VALUES ('CAN', 'ZGGG', 'Guangzhou Baiyun International Airport', 'Guangzhou', 'China', 8);

-- 3. CANCEL_REASONS (2 columns: REASON_CODE, REASON_DESCRIPTION)
INSERT INTO CANCEL_REASONS (reason_code, reason_description) VALUES ('TECH', 'Technical: Aircraft unserviceable, AOG awaiting spare part, or bird strike inspection');
INSERT INTO CANCEL_REASONS (reason_code, reason_description) VALUES ('WX',   'Weather: Severe weather at destination, airport closed, or volcanic ash advisory');
INSERT INTO CANCEL_REASONS (reason_code, reason_description) VALUES ('CREW', 'Crew: Crew sickness with no standby, out of duty hours, or no qualified crew');
INSERT INTO CANCEL_REASONS (reason_code, reason_description) VALUES ('COMM', 'Commercial: Low load consolidated with next flight, commercial decision, or route suspended');
INSERT INTO CANCEL_REASONS (reason_code, reason_description) VALUES ('ATC',  'Air Traffic Control: Airspace closure, ATC strike, or overflight permit not received');
INSERT INTO CANCEL_REASONS (reason_code, reason_description) VALUES ('OPS',  'Operations: Aircraft swap, rotation broken, operational reasons, or fuel unavailable');
INSERT INTO CANCEL_REASONS (reason_code, reason_description) VALUES ('SEC',  'Security: Security threat or civil unrest at destination');

-- 4. DELAY_CAUSES (All 3 columns: CAUSE_CODE, CAUSE_CATEGORY, CAUSE_DESCRIPTION)
INSERT INTO DELAY_CAUSES (cause_code, cause_category, cause_description) VALUES ('CARRIER', 'Airline Operations', 'Airline/Carrier delay (IATA 11-66: check-in, boarding, baggage, fueling, defects, crew)');
INSERT INTO DELAY_CAUSES (cause_code, cause_category, cause_description) VALUES ('WEATHER', 'Weather', 'Weather delay (IATA 71-75: departure/destination weather, de-icing)');
INSERT INTO DELAY_CAUSES (cause_code, cause_category, cause_description) VALUES ('NAS', 'Air Traffic Control', 'National Air System / ATC delay (IATA 81-89: ATFM en-route/destination, airport restrictions)');
INSERT INTO DELAY_CAUSES (cause_code, cause_category, cause_description) VALUES ('SECURITY', 'Security', 'Security delay (IATA 85: mandatory security screening/incidents)');
INSERT INTO DELAY_CAUSES (cause_code, cause_category, cause_description) VALUES ('LATE_AIRCRAFT', 'Aircraft Rotation', 'Late arriving aircraft / rotation (IATA 93-96: aircraft rotation, ops control)');

-- 5. AIRCRAFT (All 3 columns: AIRCRAFT_ID, MODEL_NAME, SEAT_CAPACITY)
INSERT INTO AIRCRAFT (aircraft_id, model_name, seat_capacity) VALUES ('ZZ-KGL01', 'Airbus A330-300', 274);
INSERT INTO AIRCRAFT (aircraft_id, model_name, seat_capacity) VALUES ('ZZ-KGL02', 'Airbus A330-200', 244);
INSERT INTO AIRCRAFT (aircraft_id, model_name, seat_capacity) VALUES ('ZZ-KGL03', 'Boeing 737-800', 154);
INSERT INTO AIRCRAFT (aircraft_id, model_name, seat_capacity) VALUES ('ZZ-KGL04', 'Boeing 737-800', 154);
INSERT INTO AIRCRAFT (aircraft_id, model_name, seat_capacity) VALUES ('ZZ-KGL05', 'Boeing 737-700', 120);
INSERT INTO AIRCRAFT (aircraft_id, model_name, seat_capacity) VALUES ('ZZ-KGL06', 'Bombardier CRJ-900', 75);
INSERT INTO AIRCRAFT (aircraft_id, model_name, seat_capacity) VALUES ('ZZ-KGL07', 'Bombardier CRJ-900', 75);
INSERT INTO AIRCRAFT (aircraft_id, model_name, seat_capacity) VALUES ('ZZ-KGL08', 'De Havilland Dash 8-400', 67);

-- 6. APP_USERS (All 8 columns: USER_ID, USERNAME, FULL_NAME, ROLE_ID, AIRPORT_CODE, AIRLINE_CODE, IS_ACTIVE, CREATED_AT)
INSERT INTO APP_USERS (user_id, username, full_name, role_id, airport_code, airline_code, is_active, created_at)
VALUES (1, 'admin_benitha', 'Iribagiza Benitha Laura', 1, NULL, 'ZZ', 'Y', SYSTIMESTAMP);

INSERT INTO APP_USERS (user_id, username, full_name, role_id, airport_code, airline_code, is_active, created_at)
VALUES (2, 'officer_kgl', 'Jean Bosco Mugisha', 2, 'KGL', 'ZZ', 'Y', SYSTIMESTAMP);

INSERT INTO APP_USERS (user_id, username, full_name, role_id, airport_code, airline_code, is_active, created_at)
VALUES (3, 'officer_nbo', 'Grace Wanjiku', 2, 'NBO', 'ZZ', 'Y', SYSTIMESTAMP);

INSERT INTO APP_USERS (user_id, username, full_name, role_id, airport_code, airline_code, is_active, created_at)
VALUES (4, 'analyst_ops', 'Eric Ndayishimiye', 3, NULL, 'ZZ', 'Y', SYSTIMESTAMP);

INSERT INTO APP_USERS (user_id, username, full_name, role_id, airport_code, airline_code, is_active, created_at)
VALUES (5, 'traveler_01', 'Aline Uwase', 4, NULL, NULL, 'Y', SYSTIMESTAMP);

COMMIT;

select * from roles;