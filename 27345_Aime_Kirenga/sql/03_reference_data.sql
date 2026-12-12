
INSERT INTO provinces (province_name) VALUES ('Kigali City');
INSERT INTO provinces (province_name) VALUES ('Northern');
INSERT INTO provinces (province_name) VALUES ('Southern');
INSERT INTO provinces (province_name) VALUES ('Eastern');
INSERT INTO provinces (province_name) VALUES ('Western');


INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Nyarugenge', province_id, -1.950, 30.059 FROM provinces WHERE province_name = 'Kigali City';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Gasabo', province_id, -1.935, 30.082 FROM provinces WHERE province_name = 'Kigali City';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Kicukiro', province_id, -1.971, 30.104 FROM provinces WHERE province_name = 'Kigali City';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Musanze', province_id, -1.500, 29.634 FROM provinces WHERE province_name = 'Northern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Burera', province_id, -1.470, 29.830 FROM provinces WHERE province_name = 'Northern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Gakenke', province_id, -1.695, 29.785 FROM provinces WHERE province_name = 'Northern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Gicumbi', province_id, -1.576, 30.067 FROM provinces WHERE province_name = 'Northern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Rulindo', province_id, -1.770, 29.990 FROM provinces WHERE province_name = 'Northern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Huye', province_id, -2.597, 29.739 FROM provinces WHERE province_name = 'Southern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Nyanza', province_id, -2.352, 29.751 FROM provinces WHERE province_name = 'Southern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Gisagara', province_id, -2.600, 29.830 FROM provinces WHERE province_name = 'Southern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Nyaruguru', province_id, -2.641, 29.553 FROM provinces WHERE province_name = 'Southern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Nyamagabe', province_id, -2.483, 29.567 FROM provinces WHERE province_name = 'Southern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Ruhango', province_id, -2.217, 29.783 FROM provinces WHERE province_name = 'Southern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Muhanga', province_id, -2.085, 29.756 FROM provinces WHERE province_name = 'Southern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Kamonyi', province_id, -2.010, 29.900 FROM provinces WHERE province_name = 'Southern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Rwamagana', province_id, -1.949, 30.435 FROM provinces WHERE province_name = 'Eastern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Kayonza', province_id, -1.904, 30.510 FROM provinces WHERE province_name = 'Eastern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Ngoma', province_id, -2.160, 30.543 FROM provinces WHERE province_name = 'Eastern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Kirehe', province_id, -2.250, 30.700 FROM provinces WHERE province_name = 'Eastern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Bugesera', province_id, -2.150, 30.093 FROM provinces WHERE province_name = 'Eastern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Nyagatare', province_id, -1.298, 30.325 FROM provinces WHERE province_name = 'Eastern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Gatsibo', province_id, -1.580, 30.410 FROM provinces WHERE province_name = 'Eastern';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Rubavu', province_id, -1.702, 29.256 FROM provinces WHERE province_name = 'Western';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Nyabihu', province_id, -1.630, 29.510 FROM provinces WHERE province_name = 'Western';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Ngororero', province_id, -1.860, 29.620 FROM provinces WHERE province_name = 'Western';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Rutsiro', province_id, -1.950, 29.330 FROM provinces WHERE province_name = 'Western';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Karongi', province_id, -2.060, 29.348 FROM provinces WHERE province_name = 'Western';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Nyamasheke', province_id, -2.333, 29.083 FROM provinces WHERE province_name = 'Western';
INSERT INTO districts (district_name, province_id, latitude, longitude)
  SELECT 'Rusizi', province_id, -2.484, 28.907 FROM provinces WHERE province_name = 'Western';


INSERT INTO roles (role_name) VALUES ('CITIZEN');
INSERT INTO roles (role_name) VALUES ('HEALTH_OFFICER');
INSERT INTO roles (role_name) VALUES ('ANALYST');
INSERT INTO roles (role_name) VALUES ('ADMIN');


INSERT INTO aqi_categories (category_name, min_aqi, max_aqi, health_message)
  VALUES ('Good', 0, 50, 'Air quality is satisfactory. Enjoy outdoor activities.');
INSERT INTO aqi_categories (category_name, min_aqi, max_aqi, health_message)
  VALUES ('Moderate', 51, 100, 'Acceptable air. Unusually sensitive people should reduce long or heavy outdoor exertion.');
INSERT INTO aqi_categories (category_name, min_aqi, max_aqi, health_message)
  VALUES ('Unhealthy for Sensitive Groups', 101, 150, 'Children, the elderly and people with breathing or heart problems should limit long outdoor exertion.');
INSERT INTO aqi_categories (category_name, min_aqi, max_aqi, health_message)
  VALUES ('Unhealthy', 151, 200, 'Everyone should reduce outdoor exertion. Sensitive groups should stay indoors where possible.');
INSERT INTO aqi_categories (category_name, min_aqi, max_aqi, health_message)
  VALUES ('Very Unhealthy', 201, 300, 'Health alert: everyone should avoid outdoor exertion. Sensitive groups should remain indoors.');
INSERT INTO aqi_categories (category_name, min_aqi, max_aqi, health_message)
  VALUES ('Hazardous', 301, 500, 'Emergency conditions: everyone should stay indoors and keep activity low.');


INSERT INTO thresholds (applies_to, aqi_limit) VALUES ('GENERAL', 150);
INSERT INTO thresholds (applies_to, aqi_limit) VALUES ('SENSITIVE', 100);

COMMIT;





SELECT USER FROM dual;
CREATE DIRECTORY airq_data AS 'C:\airq_data';
GRANT READ, WRITE ON DIRECTORY airq_data TO airq;