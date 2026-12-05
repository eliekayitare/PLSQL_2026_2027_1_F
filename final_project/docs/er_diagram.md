# Entity-relationship diagram

Key columns only, so it stays readable. The full list of every constraint (PK, FK, UNIQUE, CHECK) comes from the view
`v_constraints_report` (see `sql/11_documentation.sql`). GitHub draws the diagram below automatically.

```mermaid
erDiagram
    ROLES ||--o{ APP_USERS : "has role"
    DISTRICTS ||--o{ COOPERATIVES : contains
    COOPERATIVES ||--o{ SITES : owns
    CROPS ||--o{ SITES : "grown at"
    CROPS ||--o{ CROP_THRESHOLDS : "has limits"
    SITES ||--o{ WEATHER_DAILY : records
    SITES ||--o{ PREDICTIONS : "forecast for"
    SITES ||--o{ ALERTS : raises
    CROP_THRESHOLDS ||--o{ ALERTS : "crossed limit"
    WEATHER_DAILY |o--o{ ALERTS : "caused by reading"
    PREDICTIONS |o--o{ ALERTS : "caused by forecast"
    ALERTS ||--o{ ALERT_ACTIONS : "has actions"
    ALERTS ||--o{ ADVISORIES : "has advice"
    ALERTS ||--o{ CONTACT_TASKS : "needs calls"
    APP_USERS ||--o{ COOPERATIVE_USERS : "manages"
    COOPERATIVES ||--o{ COOPERATIVE_USERS : "managed by"
    APP_USERS ||--o{ USER_DISTRICTS : "looks after"
    DISTRICTS ||--o{ USER_DISTRICTS : "looked after by"
    APP_USERS ||--o{ CONTACT_TASKS : "assigned to"
    APP_USERS ||--o{ ALERT_ACTIONS : "taken by"
    APP_USERS ||--o{ ADVISORIES : "written by"
    APP_USERS ||--o{ CROP_THRESHOLDS : "last changed by"
    LOAD_REPORT ||--o{ REJECTED_ROWS : "rejected in"
    LOAD_REPORT ||--o{ DATA_FIXES : "repaired in"

    ROLES { number role_id PK
            varchar role_name UK }
    APP_USERS { number user_id PK
                varchar username UK
                number role_id FK
                varchar status "ACTIVE or INACTIVE" }
    DISTRICTS { number district_id PK
                varchar district_name UK }
    COOPERATIVES { number cooperative_id PK
                   number district_id FK
                   varchar cooperative_name UK }
    COOPERATIVE_USERS { number user_id PK, FK
                        number cooperative_id PK, FK }
    USER_DISTRICTS { number user_id PK, FK
                     number district_id PK, FK }
    CROPS { number crop_id PK
            varchar crop_name UK }
    SITES { number site_id PK
            varchar site_code UK
            number cooperative_id FK
            number crop_id FK
            number latitude
            number longitude }
    CROP_THRESHOLDS { number threshold_id PK
                      number crop_id FK
                      varchar variable
                      varchar severity
                      varchar direction
                      number limit_value }
    WEATHER_DAILY { number weather_id PK
                    number site_id FK
                    date weather_date
                    number temp_max
                    number temp_min
                    number rain_mm }
    PREDICTIONS { number prediction_id PK
                  number site_id FK
                  date target_date
                  varchar method
                  number predicted_value }
    ALERTS { number alert_id PK
             number site_id FK
             number threshold_id FK
             number weather_id FK
             number prediction_id FK
             varchar severity
             varchar status }
    ALERT_ACTIONS { number action_id PK
                    number alert_id FK
                    number taken_by FK }
    ADVISORIES { number advisory_id PK
                 number alert_id FK
                 number created_by FK
                 number approved_by FK
                 varchar status }
    MESSAGE_TEMPLATES { number template_id PK
                        varchar severity
                        varchar language }
    CONTACT_TASKS { number task_id PK
                    number alert_id FK
                    number assigned_to FK
                    varchar task_type
                    varchar status }
    AUDIT_LOG { number audit_id PK
                varchar table_name
                varchar action
                varchar changed_by }
    LOAD_REPORT { number load_id PK
                  varchar source_name }
    REJECTED_ROWS { number reject_id PK
                    number load_id FK
                    varchar reason }
    DATA_FIXES { number fix_id PK
                 number load_id FK
                 varchar fix_applied }
```

Staging tables (`stg_weather_json`, `stg_weather_raw`, `ext_sites_raw`) hold raw data before cleaning and have no relationships on purpose.
