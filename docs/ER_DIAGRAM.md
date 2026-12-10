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
        VARCHAR2_30 role_name UK
        VARCHAR2_200 description
    }
    SHIPPING_MODES {
        NUMBER shipping_mode_id PK
        VARCHAR2_30 mode_name UK
        NUMBER_2 max_sla_days
        VARCHAR2_200 description
    }
    GEO_LOCATIONS {
        NUMBER location_id PK
        VARCHAR2_50 market UK
        VARCHAR2_60 region UK
        VARCHAR2_80 country UK
        VARCHAR2_80 state_province UK
        VARCHAR2_80 city UK
        VARCHAR2_25 postal_code UK
    }
    PRODUCT_CATEGORIES {
        NUMBER category_id PK
        NUMBER source_category_id UK
        VARCHAR2_100 category_name UK
        VARCHAR2_100 department_name UK
    }
    ROLE_PERMISSIONS {
        NUMBER role_perm_id PK
        NUMBER role_id FK,UK
        VARCHAR2_40 permission_code UK
        VARCHAR2_200 description
    }
    APP_USERS {
        NUMBER user_id PK
        VARCHAR2_40 username UK
        VARCHAR2_100 full_name
        VARCHAR2_120 email UK
        NUMBER role_id FK
        VARCHAR2_15 account_status
        TIMESTAMP created_at
    }
    CUSTOMERS {
        NUMBER customer_id PK
        NUMBER source_customer_id UK
        VARCHAR2_80 first_name
        VARCHAR2_80 last_name
        VARCHAR2_40 segment
        NUMBER location_id FK
    }
    PRODUCTS {
        NUMBER product_id PK
        NUMBER source_product_id UK
        VARCHAR2_200 product_name
        NUMBER category_id FK
        NUMBER_12_2 unit_price
        VARCHAR2_20 product_status
    }
    POLICY_CONFIG {
        VARCHAR2_40 policy_key PK
        NUMBER_12_2 policy_value
        VARCHAR2_20 unit
        VARCHAR2_250 description
        NUMBER updated_by FK
        TIMESTAMP updated_at
    }
    ORDERS {
        NUMBER order_id PK
        NUMBER source_order_id UK
        NUMBER customer_id FK
        NUMBER order_location_id FK
        NUMBER created_by FK
        DATE order_date
        VARCHAR2_25 order_status
        CHAR_1 is_suspected_fraud
        NUMBER_12_2 gross_amount
        NUMBER_6_4 discount_rate
        NUMBER_12_2 net_sales
        NUMBER_12_2 net_profit
    }
    ORDER_ITEMS {
        NUMBER order_item_id PK
        NUMBER source_item_id UK
        NUMBER order_id FK
        NUMBER product_id FK
        NUMBER_4 quantity
        NUMBER_12_2 unit_price
        NUMBER_6_4 item_discount_rate
        NUMBER_12_2 line_sales
        NUMBER_12_2 line_profit
    }
    PAYMENTS {
        NUMBER payment_id PK
        NUMBER order_id FK,UK
        VARCHAR2_30 payment_type
        VARCHAR2_20 payment_status
        NUMBER_12_2 amount_paid
        DATE payment_date
    }
    SHIPMENTS {
        NUMBER shipment_id PK
        NUMBER order_id FK,UK
        NUMBER shipping_mode_id FK
        VARCHAR2_60 carrier_name
        NUMBER_3 scheduled_transit_days
        DATE dispatch_date
        DATE delivery_date
        NUMBER_3 actual_transit_days
        VARCHAR2_25 delivery_status
    }
    RISK_REVIEWS {
        NUMBER review_id PK
        NUMBER order_id FK
        VARCHAR2_40 trigger_reason
        VARCHAR2_25 review_status
        NUMBER reviewed_by FK
        VARCHAR2_400 decision_notes
        TIMESTAMP created_at
        TIMESTAMP reviewed_at
    }
    SHIPMENT_ALERTS {
        NUMBER alert_id PK
        NUMBER shipment_id FK
        NUMBER order_id FK
        NUMBER_3 scheduled_days
        NUMBER_3 actual_days
        NUMBER_3 delay_days
        VARCHAR2_20 alert_status
        NUMBER resolved_by FK
        VARCHAR2_400 resolution_notes
        TIMESTAMP created_at
        TIMESTAMP resolved_at
    }
    AUDIT_LOG {
        NUMBER audit_id PK
        NUMBER app_user_id FK
        VARCHAR2_50 action_type
        VARCHAR2_40 table_name
        VARCHAR2_60 record_id
        VARCHAR2_500 old_value
        VARCHAR2_500 new_value
        TIMESTAMP action_timestamp
    }
    STG_DATACO_RAW {
        VARCHAR2_50 payment_type_raw
        VARCHAR2_30 days_shipping_real_raw
        VARCHAR2_30 days_shipment_sched_raw
        VARCHAR2_40 benefit_per_order_raw
        VARCHAR2_40 sales_per_customer_raw
        VARCHAR2_50 delivery_status_raw
        VARCHAR2_20 late_delivery_risk_raw
        VARCHAR2_30 category_id_raw
        VARCHAR2_150 category_name_raw
        VARCHAR2_100 customer_city_raw
        VARCHAR2_100 customer_country_raw
        VARCHAR2_150 customer_email_raw
        VARCHAR2_100 customer_fname_raw
        VARCHAR2_30 customer_id_raw
        VARCHAR2_100 customer_lname_raw
        VARCHAR2_100 customer_password_raw
        VARCHAR2_50 customer_segment_raw
        VARCHAR2_100 customer_state_raw
        VARCHAR2_200 customer_street_raw
        VARCHAR2_40 customer_zipcode_raw
        VARCHAR2_30 department_id_raw
        VARCHAR2_150 department_name_raw
        VARCHAR2_40 latitude_raw
        VARCHAR2_40 longitude_raw
        VARCHAR2_60 market_raw
        VARCHAR2_100 order_city_raw
        VARCHAR2_100 order_country_raw
        VARCHAR2_30 order_customer_id_raw
        VARCHAR2_50 order_date_raw
        VARCHAR2_30 order_id_raw
        VARCHAR2_30 order_item_cardprod_id_raw
        VARCHAR2_40 order_item_discount_raw
        VARCHAR2_40 order_item_discount_rate_raw
        VARCHAR2_30 order_item_id_raw
        VARCHAR2_40 order_item_prod_price_raw
        VARCHAR2_40 order_item_profit_ratio_raw
        VARCHAR2_30 order_item_quantity_raw
        VARCHAR2_40 sales_raw
        VARCHAR2_40 order_item_total_raw
        VARCHAR2_40 order_profit_per_order_raw
        VARCHAR2_80 order_region_raw
        VARCHAR2_100 order_state_raw
        VARCHAR2_50 order_status_raw
        VARCHAR2_40 order_zipcode_raw
        VARCHAR2_30 product_card_id_raw
        VARCHAR2_30 product_category_id_raw
        VARCHAR2_500 product_description_raw
        VARCHAR2_300 product_image_raw
        VARCHAR2_250 product_name_raw
        VARCHAR2_40 product_price_raw
        VARCHAR2_30 product_status_raw
        VARCHAR2_50 shipping_date_raw
        VARCHAR2_50 shipping_mode_raw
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
        VARCHAR2_20 run_status
    }
    ETL_REJECTED_RECORDS {
        NUMBER reject_id PK
        NUMBER run_id FK
        NUMBER stg_row_id
        VARCHAR2_40 source_order_id
        VARCHAR2_40 source_item_id
        VARCHAR2_40 rejection_code
        VARCHAR2_400 rejection_reason
        VARCHAR2_500 raw_record_summary
        TIMESTAMP rejected_at
    }
```
