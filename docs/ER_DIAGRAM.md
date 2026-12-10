# STFL-RMS Complete Entity-Relationship Diagram (All 19 Tables)

```mermaid
erDiagram
    ROLES ||--o| ROLE_PERMISSIONS : "role_id"
    ROLES ||--o{ APP_USERS : "role_id"
    GEO_LOCATIONS ||--o{ CUSTOMERS : "location_id"
    PRODUCT_CATEGORIES ||--o{ PRODUCTS : "category_id"
    APP_USERS ||--o{ POLICY_CONFIG : "updated_by"
    CUSTOMERS ||--o{ ORDERS : "customer_id"
    GEO_LOCATIONS ||--o{ ORDERS : "order_location_id"
    APP_USERS ||--o{ ORDERS : "created_by"
    ORDERS ||--o{ ORDER_ITEMS : "order_id"
    PRODUCTS ||--o{ ORDER_ITEMS : "product_id"
    ORDERS ||--o| PAYMENTS : "order_id"
    ORDERS ||--o| SHIPMENTS : "order_id"
    SHIPPING_MODES ||--o{ SHIPMENTS : "shipping_mode_id"
    ORDERS ||--o{ RISK_REVIEWS : "order_id"
    APP_USERS ||--o{ RISK_REVIEWS : "reviewed_by"
    SHIPMENTS ||--o{ SHIPMENT_ALERTS : "shipment_id"
    ORDERS ||--o{ SHIPMENT_ALERTS : "order_id"
    APP_USERS ||--o{ SHIPMENT_ALERTS : "resolved_by"
    APP_USERS ||--o{ AUDIT_LOG : "app_user_id"
    APP_USERS ||--o{ ETL_LOAD_RUNS : "triggered_by"
    ETL_LOAD_RUNS ||--o{ ETL_REJECTED_RECORDS : "run_id"
    ROLES {
        NUMBER role_id PK
        VARCHAR2(30) role_name UQ
        VARCHAR2(200) description
    }
    SHIPPING_MODES {
        NUMBER shipping_mode_id PK
        VARCHAR2(30) mode_name UQ
        NUMBER(2) max_sla_days
        VARCHAR2(200) description
    }
    GEO_LOCATIONS {
        NUMBER location_id PK
        VARCHAR2(50) market UQ
        VARCHAR2(60) region UQ
        VARCHAR2(80) country UQ
        VARCHAR2(80) state_province UQ
        VARCHAR2(80) city UQ
        VARCHAR2(25) postal_code UQ
    }
    PRODUCT_CATEGORIES {
        NUMBER category_id PK
        NUMBER source_category_id UQ
        VARCHAR2(100) category_name UQ
        VARCHAR2(100) department_name UQ
    }
    ROLE_PERMISSIONS {
        NUMBER role_perm_id PK
        NUMBER role_id FK,UQ
        VARCHAR2(40) permission_code UQ
        VARCHAR2(200) description
    }
    APP_USERS {
        NUMBER user_id PK
        VARCHAR2(40) username UQ
        VARCHAR2(100) full_name
        VARCHAR2(120) email UQ
        NUMBER role_id FK
        VARCHAR2(15) account_status
        TIMESTAMP created_at
    }
    CUSTOMERS {
        NUMBER customer_id PK
        NUMBER source_customer_id UQ
        VARCHAR2(80) first_name
        VARCHAR2(80) last_name
        VARCHAR2(40) segment
        NUMBER location_id FK
    }
    PRODUCTS {
        NUMBER product_id PK
        NUMBER source_product_id UQ
        VARCHAR2(200) product_name
        NUMBER category_id FK
        NUMBER(12,2) unit_price
        VARCHAR2(20) product_status
    }
    POLICY_CONFIG {
        VARCHAR2(40) policy_key PK
        NUMBER(12,2) policy_value
        VARCHAR2(20) unit
        VARCHAR2(250) description
        NUMBER updated_by FK
        TIMESTAMP updated_at
    }
    ORDERS {
        NUMBER order_id PK
        NUMBER source_order_id UQ
        NUMBER customer_id FK
        NUMBER order_location_id FK
        NUMBER created_by FK
        DATE order_date
        VARCHAR2(25) order_status
        CHAR(1) is_suspected_fraud
        NUMBER(12,2) gross_amount
        NUMBER(6,4) discount_rate
        NUMBER(12,2) net_sales
        NUMBER(12,2) net_profit
    }
    ORDER_ITEMS {
        NUMBER order_item_id PK
        NUMBER source_item_id UQ
        NUMBER order_id FK
        NUMBER product_id FK
        NUMBER(4) quantity
        NUMBER(12,2) unit_price
        NUMBER(6,4) item_discount_rate
        NUMBER(12,2) line_sales
        NUMBER(12,2) line_profit
    }
    PAYMENTS {
        NUMBER payment_id PK
        NUMBER order_id FK,UQ
        VARCHAR2(30) payment_type
        VARCHAR2(20) payment_status
        NUMBER(12,2) amount_paid
        DATE payment_date
    }
    SHIPMENTS {
        NUMBER shipment_id PK
        NUMBER order_id FK,UQ
        NUMBER shipping_mode_id FK
        VARCHAR2(60) carrier_name
        NUMBER(3) scheduled_transit_days
        DATE dispatch_date
        DATE delivery_date
        NUMBER(3) actual_transit_days
        VARCHAR2(25) delivery_status
    }
    RISK_REVIEWS {
        NUMBER review_id PK
        NUMBER order_id FK
        VARCHAR2(40) trigger_reason
        VARCHAR2(25) review_status
        NUMBER reviewed_by FK
        VARCHAR2(400) decision_notes
        TIMESTAMP created_at
        TIMESTAMP reviewed_at
    }
    SHIPMENT_ALERTS {
        NUMBER alert_id PK
        NUMBER shipment_id FK
        NUMBER order_id FK
        NUMBER(3) scheduled_days
        NUMBER(3) actual_days
        NUMBER(3) delay_days
        VARCHAR2(20) alert_status
        NUMBER resolved_by FK
        VARCHAR2(400) resolution_notes
        TIMESTAMP created_at
        TIMESTAMP resolved_at
    }
    AUDIT_LOG {
        NUMBER audit_id PK
        NUMBER app_user_id FK
        VARCHAR2(50) action_type
        VARCHAR2(40) table_name
        VARCHAR2(60) record_id
        VARCHAR2(500) old_value
        VARCHAR2(500) new_value
        TIMESTAMP action_timestamp
    }
    STG_DATACO_RAW {
        VARCHAR2(50) payment_type_raw
        VARCHAR2(30) days_shipping_real_raw
        VARCHAR2(30) days_shipment_sched_raw
        VARCHAR2(40) benefit_per_order_raw
        VARCHAR2(40) sales_per_customer_raw
        VARCHAR2(50) delivery_status_raw
        VARCHAR2(20) late_delivery_risk_raw
        VARCHAR2(30) category_id_raw
        VARCHAR2(150) category_name_raw
        VARCHAR2(100) customer_city_raw
        VARCHAR2(100) customer_country_raw
        VARCHAR2(150) customer_email_raw
        VARCHAR2(100) customer_fname_raw
        VARCHAR2(30) customer_id_raw
        VARCHAR2(100) customer_lname_raw
        VARCHAR2(100) customer_password_raw
        VARCHAR2(50) customer_segment_raw
        VARCHAR2(100) customer_state_raw
        VARCHAR2(200) customer_street_raw
        VARCHAR2(40) customer_zipcode_raw
        VARCHAR2(30) department_id_raw
        VARCHAR2(150) department_name_raw
        VARCHAR2(40) latitude_raw
        VARCHAR2(40) longitude_raw
        VARCHAR2(60) market_raw
        VARCHAR2(100) order_city_raw
        VARCHAR2(100) order_country_raw
        VARCHAR2(30) order_customer_id_raw
        VARCHAR2(50) order_date_raw
        VARCHAR2(30) order_id_raw
        VARCHAR2(30) order_item_cardprod_id_raw
        VARCHAR2(40) order_item_discount_raw
        VARCHAR2(40) order_item_discount_rate_raw
        VARCHAR2(30) order_item_id_raw
        VARCHAR2(40) order_item_prod_price_raw
        VARCHAR2(40) order_item_profit_ratio_raw
        VARCHAR2(30) order_item_quantity_raw
        VARCHAR2(40) sales_raw
        VARCHAR2(40) order_item_total_raw
        VARCHAR2(40) order_profit_per_order_raw
        VARCHAR2(80) order_region_raw
        VARCHAR2(100) order_state_raw
        VARCHAR2(50) order_status_raw
        VARCHAR2(40) order_zipcode_raw
        VARCHAR2(30) product_card_id_raw
        VARCHAR2(30) product_category_id_raw
        VARCHAR2(500) product_description_raw
        VARCHAR2(300) product_image_raw
        VARCHAR2(250) product_name_raw
        VARCHAR2(40) product_price_raw
        VARCHAR2(30) product_status_raw
        VARCHAR2(50) shipping_date_raw
        VARCHAR2(50) shipping_mode_raw
        NUMBER stg_row_id PK
    }
    ETL_LOAD_RUNS {
        NUMBER run_id PK
        NUMBER triggered_by FK
        TIMESTAMP started_at
        TIMESTAMP completed_at
        NUMBER total_rows_read
        NUMBER total_rows_loaded
        NUMBER total_rows_rejected
        VARCHAR2(20) run_status
    }
    ETL_REJECTED_RECORDS {
        NUMBER reject_id PK
        NUMBER run_id FK
        NUMBER stg_row_id
        VARCHAR2(40) source_order_id
        VARCHAR2(40) source_item_id
        VARCHAR2(40) rejection_code
        VARCHAR2(400) rejection_reason
        VARCHAR2(500) raw_record_summary
        TIMESTAMP rejected_at
    }
```
