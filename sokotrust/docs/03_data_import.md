# 3. Real data: Olist adaptation and import

**Source:** Brazilian E-Commerce Public Dataset by Olist (Kaggle), about 100,000 anonymised orders from 2016–2018.
It has 9 files, of which 8 are used (geolocation is not needed).

## 3.1 Profile of the file already checked

`olist_customers_dataset.csv` (the file supplied with the project brief) was read with
`data/load_staging.py --dry-run` and profiled in Python:

| Fact | Value |
|---|---|
| Rows | 99,441 |
| Missing values | 0 in every column |
| Duplicate `customer_id` | 0 |
| Distinct real persons (`customer_unique_id`) | 96,096. Olist creates a new `customer_id` for every order |
| States | 27. São Paulo (SP) alone has 41,746 customers (42%) |
| Zip prefix | always 5 characters. Kept as text so leading zeros survive (e.g. `01151`) |

The other seven files must be downloaded from Kaggle into `data/olist/`. Their row counts and
rejection figures are produced by the import run (`import_run.log`, view `V_IMPORT_REPORT`).

## 3.2 Adaptations to Rwanda (all documented, all configurable)

| Topic | Rule applied | Where |
|---|---|---|
| Currency | 1 BRL = **262.70 RWF** (reference rate of 13 Nov 2026, exchangerate.guru; other sources that month ranged ~255–295). Prices and freight are converted per item and rounded to whole RWF. Historical prices are not adjusted for inflation | `SYSTEM_CONFIG.BRL_TO_RWF`, `IMPORT_PKG` |
| Regions | Each of the 27 Brazilian states maps to one of the 30 Rwandan districts. The busiest states map to Kigali and the secondary cities (SP→Gasabo, RJ→Kicukiro, MG→Nyarugenge, RS→Musanze, PR→Huye, SC→Rubavu…). Gisagara, Ngororero and Nyamasheke receive no data | `REGION_MAP` |
| Payments | credit_card, debit_card → **MTN_MOMO**; boleto, voucher → **AIRTEL_MONEY**. The original type is kept in `source_payment_type` | `IMPORT_PKG.IMPORT_PAYMENTS` |
| Order status | delivered→DELIVERED, shipped→SHIPPED, invoiced/processing/approved→APPROVED, created→CREATED, canceled/unavailable→CANCELLED | `IMPORT_PKG.IMPORT_ORDERS` |
| Late delivery | `TRUNC(delivered) > TRUNC(estimated delivery date)`, `late_days` = the difference | orders import + `TRG_ORDERS_BU` |
| Products | Olist products are not owned by one seller, so one listing is created per (product, seller) pair found in the order items. Price = the average item price of that pair | `IMPORT_PKG.IMPORT_PRODUCTS` |
| Licences | **Simulated.** One test licence per seller, chosen reproducibly from `ORA_HASH(seller_id)`: 80% verified, 5% verified but expiring within 30 days, 5% expired, 4% suspended, 3% rejected, 3% pending. `is_simulated='Y'`, licence numbers `SIM-LIC-…`, RDB numbers start with 9. **These are not RDB records.** | `GENERATE_TEST_LICENCES` |
| Seller names | `Olist Seller ABC123` (from the id). The real names are anonymised by Olist | sellers import |
| Complaints | Reviews with **score 1–2 and a comment** become complaint test records. Filing time = the customer's answer time (real) | `IMPORT_COMPLAINTS` |
| Complaint handling | **Simulated** (Olist has no seller responses). 15% of sellers are modelled as poor handlers: 35% late acknowledgements and 20% late responses, against 3% and 1% for normal sellers. Reproducible through `ORA_HASH`, flagged `handling_simulated='Y'`, parameters `SIM_*` in SYSTEM_CONFIG | `IMPORT_COMPLAINTS` |
| Reviews | Review date = the customer answer timestamp. Rule 4 is applied to history too: only delivered orders, after the delivery date, once per order | `IMPORT_REVIEWS` |

## 3.3 Pipeline

```
CSV / .csv.zip ──load_staging.py──▶ STG_* (all VARCHAR2, no validation)
        ──IMPORT_PKG.RUN_FULL_IMPORT──▶ customers → sellers → test licences → products → orders
                                        → order items → payments → reviews → complaints → post-processing
```

Each step (see the header of `14_body_import.sql`):

1. A **validation query** labels each staging row with a reason code, or NULL when it is valid.
2. **BULK COLLECT … LIMIT 10000** reads the rows in chunks.
3. **FORALL … SAVE EXCEPTIONS** inserts the valid rows. Rows refused by a constraint or trigger are caught
   through `SQL%BULK_EXCEPTIONS` and logged as `DB_REJECTED` with the Oracle message.
4. Invalid rows go to **IMPORT_REJECTS** (a FORALL insert) with the reason and the raw data.
5. **IMPORT_RUNS** records processed, imported and rejected rows, start and end time (→ duration) and status
   (SUCCESS / PARTIAL / FAILED).

The import runs in `IMPORT` mode, so the triggers still validate every row but skip per-row follow-up work.
Post-processing then runs the rules once, set-based, in normal mode: historical acknowledgement alerts,
RESPONSE_DEADLINE_MISSED violations dated at the missed deadline, Rule 5 detection on the real reviews,
Trust Scores and Rule 8 for every seller, and licence expiry warnings.

### Reason codes

| Code | Meaning |
|---|---|
| MISSING_KEY / MISSING_VALUE | A required identifier or value is empty |
| INVALID_ID / INVALID_VALUE / INVALID_DATE / INVALID_STATUS / INVALID_METHOD / INVALID_AMOUNT | Wrong format or a value that cannot be mapped |
| DUPLICATE | The same key appears again in the file (the first one is kept) |
| UNKNOWN_CUSTOMER / UNKNOWN_SELLER / UNKNOWN_PRODUCT / UNKNOWN_REGION | The reference does not exist |
| PARENT_ORDER_REJECTED | The child row belongs to an order that was rejected |
| NO_ITEMS / NO_PAYMENT / NO_SALES / INVALID_ITEMS | An incomplete order or product |
| RULE6_PAYMENT_MISMATCH | Payments differ from items + freight by more than 0.01 BRL (e.g. instalment interest) |
| INVALID_SEQUENCE | Timestamps out of order (e.g. delivered before shipped) |
| RULE4_NOT_DELIVERED / RULE4_BEFORE_DELIVERY / RULE4_ONCE_PER_ORDER / RULE4_INVALID_SCORE | Review breaks Rule 4 |
| ZERO_AMOUNT | A payment of 0 (empty voucher) |
| DB_REJECTED | Refused by a constraint or trigger (the Oracle message is stored) |

**Missing-value handling:** a missing product category becomes `uncategorised` (counted in the run message).
A missing approval time on a progressed order is replaced by the purchase time (counted). A missing
delivery or carrier date on a delivered or shipped order causes a rejection. Missing instalments become 1.

### Import report

`50_run_import.sql` prints the report through `REPORT_PKG.PRINT_IMPORT_REPORT`: per entity the rows
processed, imported, rejected, the duration and the status, followed by the rejection reasons with counts
and examples. The same data is in views `V_IMPORT_REPORT` and `V_IMPORT_REJECT_REASONS`, and on the admin
dashboard. **Paste the real output into the final report. No numbers are pre-filled.**
