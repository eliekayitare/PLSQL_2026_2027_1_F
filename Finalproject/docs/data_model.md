# Driving School Management System (DSMS) — Data Model

## Entity-Relationship Diagram

![DSMS Entity-Relationship Diagram](er_diagram.png)

```mermaid
erDiagram
    APP_USERS ||--o| INSTRUCTORS : "has profile"
    APP_USERS ||--o| STUDENTS : "has profile"
    COURSE_PACKAGES ||--o{ ENROLLMENTS : "defines hours & fee"
    INSTRUCTORS ||--o{ ENROLLMENTS : "assigned to"
    STUDENTS ||--o{ ENROLLMENTS : "enrolls in"
    ENROLLMENTS ||--o{ PAYMENTS : "paid via"
    ENROLLMENTS ||--o{ LESSONS : "schedules"
    INSTRUCTORS ||--o{ LESSONS : "teaches"
    VEHICLES ||--o{ LESSONS : "used in"
    VEHICLES ||--o{ VEHICLE_MAINTENANCE_LOGS : "serviced in"
    ENROLLMENTS ||--o{ MOCK_TESTS : "evaluated in"
    INSTRUCTORS ||--o{ MOCK_TESTS : "grades"
    ENROLLMENTS ||--o{ ROAD_TESTS : "books"
    VEHICLES ||--o{ ROAD_TESTS : "assigned to"
    STUDENTS ||--o{ ALERTS : "receives"
    STUDENTS ||--o{ PASS_PREDICTIONS : "forecasted in"

    APP_USERS {
        number user_id PK
        varchar username UK
        varchar role
        varchar status
    }
    COURSE_PACKAGES {
        number package_id PK
        varchar package_name UK
        number required_hours
        number cost
    }
    INSTRUCTORS {
        number instructor_id PK
        number user_id FK
        varchar first_name
        varchar last_name
        varchar status
    }
    STUDENTS {
        number student_id PK
        number user_id FK
        varchar national_id UK
        varchar first_name
        varchar last_name
        varchar status
    }
    ENROLLMENTS {
        number enrollment_id PK
        number student_id FK
        number package_id FK
        number assigned_instructor_id FK
        number total_hours_completed
        number required_hours
    }
    PAYMENTS {
        number payment_id PK
        number enrollment_id FK
        number amount_paid
        number tuition_balance
    }
    VEHICLES {
        number vehicle_id PK
        varchar registration_number UK
        varchar make_model
        date insurance_expiry
        date inspection_expiry
        varchar status
    }
    VEHICLE_MAINTENANCE_LOGS {
        number log_id PK
        number vehicle_id FK
        date maintenance_date
        number cost
    }
    LESSONS {
        number lesson_id PK
        number enrollment_id FK
        number instructor_id FK
        number vehicle_id FK
        date lesson_date
        number duration_hours
    }
    MOCK_TESTS {
        number mock_test_id PK
        number enrollment_id FK
        number instructor_id FK
        number score
        varchar pass_fail
        number remedial_hours_assigned
    }
    ROAD_TESTS {
        number road_test_id PK
        number enrollment_id FK
        number vehicle_id FK
        date test_date
        varchar result
    }
    ALERTS {
        number alert_id PK
        number student_id FK
        varchar alert_type
        varchar severity
    }
    AUDIT_LOG {
        number audit_id PK
        varchar table_name
        varchar operation
        varchar updated_by
    }
    HIST_GOV_DRIVING_TESTS {
        number historical_test_id PK
        number year
        varchar age_group
        varchar gender
        number total_tests
        number passed_tests
        number pass_rate_pct
    }
    PASS_PREDICTIONS {
        number prediction_id PK
        number student_id FK
        number predicted_pass_prob
        varchar risk_tier
    }