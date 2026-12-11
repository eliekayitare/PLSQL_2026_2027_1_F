CREATE TABLE provinces (
  province_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  province_name VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_provinces PRIMARY KEY (province_id),
  CONSTRAINT uq_provinces_name UNIQUE (province_name)
);

CREATE TABLE grid_areas (
  grid_area_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  grid_code      VARCHAR2(10) NOT NULL,
  latitude       NUMBER(8,5)  NOT NULL,
  longitude      NUMBER(8,5)  NOT NULL,
  elevation_m    NUMBER(5),
  CONSTRAINT pk_grid_areas PRIMARY KEY (grid_area_id),
  CONSTRAINT uq_grid_areas_code UNIQUE (grid_code),
  CONSTRAINT ck_grid_lat CHECK (latitude  BETWEEN -2.9 AND -1.0),
  CONSTRAINT ck_grid_lon CHECK (longitude BETWEEN 28.8 AND 31.0)
);

CREATE TABLE districts (
  district_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  district_name  VARCHAR2(30) NOT NULL,
  province_id    NUMBER       NOT NULL,
  grid_area_id   NUMBER,
  latitude       NUMBER(8,5)  NOT NULL,
  longitude      NUMBER(8,5)  NOT NULL,
  CONSTRAINT pk_districts PRIMARY KEY (district_id),
  CONSTRAINT uq_districts_name UNIQUE (district_name),
  CONSTRAINT fk_districts_province FOREIGN KEY (province_id)
    REFERENCES provinces (province_id),
  CONSTRAINT fk_districts_grid FOREIGN KEY (grid_area_id)
    REFERENCES grid_areas (grid_area_id),
  CONSTRAINT ck_dist_lat CHECK (latitude  BETWEEN -2.9 AND -1.0),
  CONSTRAINT ck_dist_lon CHECK (longitude BETWEEN 28.8 AND 31.0)
);