# Repository Catalogue

**Table of contents**

- [1. Repository map](#1-repository-map)
- [2. Run order](#2-run-order)
- [3. Data catalogue](#3-data-catalogue)
- [4. Data sources and quality](#4-data-sources-and-quality)
- [End of Part 1](#end-of-part-1)

**Last verified from files on 2026-12-12**

## 1. Repository map

File-class keys: **RUN** = executable script/SQL to run; **TEST** = test or verification; **GENERATOR** = creates SQL/code/data; **DOC** = documentation/catalogue; **DATA** = data or data fixture; **SOURCE CODE** = implementation source.

The project repository is the `Final Project` tree. `.git/` is Git repository metadata; its contents were not individually inventoried in the repository files.

### Data lake

- `Datalake/` - SOURCE/raw and intermediate data stage.
- `Datalake/activities_all_1000.csv` - **DATA**: cleaned 1,000-row activity collection.
- `Datalake/activities_power_simulated.csv` - **DATA**: first 100 AI-simulated activities.
- `Datalake/activities_vs_consumption.txt` - **DATA**: 900 later AI-simulated activity records without a header.
- `Datalake/activities_vs_zoning_groups.csv` - **not found in the repository**.
- `Datalake/activity_zoning_groups.csv` - **DATA**: activity-to-zoning-group model output.
- `Datalake/data_lake_catalogue.txt` - **DOC**: complete catalogue of the raw data lake.
- `Datalake/district_sector_census.txt` - **DATA**: census/sector support text.
- `Datalake/geoBoundaries-RWA-ADM2_simplified.geojson` - **DATA**: Rwanda district boundary data.
- `Datalake/geoBoundaries-RWA-ADM3_simplified.geojson` - **DATA**: Rwanda sector boundary data.
- `Datalake/grid_lines_raw.txt` - **DATA**: raw 2004 transmission-line extraction.
- `Datalake/grid_nodes_coordinates.txt` - **DATA**: derived station coordinates.
- `Datalake/grid_nodes_coords_raw.txt` - **DATA**: raw coordinate derivation.
- `Datalake/grid_nodes_raw.txt` - **DATA**: raw node extraction.
- `Datalake/reg_projects.txt` - **DATA**: REG project data extracted from public project pages.
- `Datalake/sector_station_map.txt` - **not found in the repository**.
- `Datalake/sector_station_map_raw.txt` - **DATA**: nearest-station mapping extraction.
- `Datalake/sector_zoning_simulated.csv` - **DATA**: simulated sector zoning output.
- `Datalake/sector_load_estimate.csv` - **not found in the repository**.
- `Datalake/station_catchment.txt` - **DATA**: station catchment narrative data.
- `Datalake/station_catchment_raw.txt` - **DATA**: raw station catchment extraction.
- `Datalake/station_headroom.csv` - **DATA**: modelled station headroom output.
- `Datalake/zone_rules.csv` - **not found in the repository**.
- `Datalake/sector_group_verdicts.csv` - **not found in the repository**.
- `Datalake/Scripts/` - model-script subfolder.
- `Datalake/Scripts/headroom_model.py` - **RUN/SOURCE CODE**: calculates sector loads and station headroom.
- `Datalake/Scripts/zoning_model.py` - **RUN/SOURCE CODE**: creates simulated zoning and zone-rule outputs.

### SQL warehouse

- `SQL/` - SQL-stage scripts for creating/loading/verifying the warehouse.
- `SQL/00_create_user.sql` - **RUN**: optional `outage_dw` schema creation as `SYSTEM`.
- `SQL/00_drop_tables.sql` - **RUN**: drops warehouse tables/view.
- `SQL/01_create_tables.sql` - **RUN**: creates 23 tables and comments.
- `SQL/02_load_data.sql` - **RUN/GENERATOR**: inserts 5,011 warehouse rows.
- `SQL/03_verify.sql` - **TEST**: row-count and constraint/business checks.
- `SQL/04_views.sql` - **RUN**: creates `v_sector_group_verdict`.
- `SQL/all_in_one.sql` - **RUN**: combined warehouse build script.
- `SQL/README_sql_stage.txt` - **DOC**: SQL build, test, design and first-query guide.
- `SQL/descriptions.json` - **DATA/GENERATOR input**: table and column descriptions.
- `SQL/gen_sql.py` - **GENERATOR**: generates Oracle warehouse scripts from CSVs and descriptions.

### Data warehouse

- `Data Warehouse/` - cleaned, structured CSV warehouse tables and cleaning evidence.
- `Data Warehouse/23_*` or generated table subfolders - **not found in the repository**; tables are CSV files at folder level.
- `Data Warehouse/activity.csv` - **DATA**: 1,000 activities.
- `Data Warehouse/activity_category.csv` - **DATA**: 6 categories.
- `Data Warehouse/activity_subcategory.csv` - **DATA**: 318 subcategories.
- `Data Warehouse/activity_scale.csv` - **DATA**: 4 scales.
- `Data Warehouse/zoning_group.csv` - **DATA**: 12 zoning groups.
- `Data Warehouse/district.csv` - **DATA**: 30 districts.
- `Data Warehouse/sector.csv` - **DATA**: 416 sectors.
- `Data Warehouse/sector_alias.csv` - **DATA**: sector aliases/nicknames.
- `Data Warehouse/station.csv` - **DATA**: 38 grid nodes.
- `Data Warehouse/station_alias.csv` - **DATA**: 42 station aliases.
- `Data Warehouse/grid_line.csv` - **DATA**: 38 grid-line features.
- `Data Warehouse/sector_station.csv` - **DATA**: 416 sector-to-station assignments.
- `Data Warehouse/zone.csv` - **DATA**: 13 zones.
- `Data Warehouse/zone_rule.csv` - **DATA**: 156 zone/group rules.
- `Data Warehouse/sector_zoning.csv` - **DATA**: 416 sector zoning summaries.
- `Data Warehouse/sector_zone.csv` - **DATA**: 1,530 sector/zone pairs.
- `Data Warehouse/sector_load_result.csv` - **DATA**: 416 sector model results.
- `Data Warehouse/model_run.csv` - **DATA**: 1 model run.
- `Data Warehouse/model_parameter.csv` - **DATA**: 22 model parameters.
- `Data Warehouse/station_load_result.csv` - **DATA**: 32 station model results.
- `Data Warehouse/reg_project.csv` - **DATA**: 38 REG projects.
- `Data Warehouse/project_line.csv` - **DATA**: 17 project lines.
- `Data Warehouse/project_capacity.csv` - **DATA**: 23 project capacity points.
- `Data Warehouse/project_output.csv` - **DATA**: 27 project outputs.
- `Data Warehouse/District.csv`, `Grid_line.csv`, `Locations_grid_attribute_spec.txt`, `Locations_grid_cleaning_log.txt`, `Model_parameter.csv`, `Model_run.csv`, `Project_capacity.csv`, `Project_output.csv`, `Reg_projects_attribute_spec.txt`, `Sector.csv`, `Sector_load_result.csv`, `Sector_station.csv`, `Sector_zone.csv`, `Sector_zoning.csv`, `Station.csv`, `Station_alias.csv`, `Station_load_result.csv`, `Zone_rule.csv`, `Zoning_attribute_spec.txt`, `activity_attribute_spec.txt`, `activity_category.csv`, `activity_cleaning_log.txt`, `activity_scale.csv`, `activity_subcategory.csv`, `check_warehouse.py`, `clean_activities.py`, `Clean_locations_grid.py`, `clean_reg_projects.py`, `Clean_reg_projects.py`, `clean_zoning.py`, `Clean_zoning.py`, `entities.txt`, `sector_alias.csv`, `zone.csv`, `zoning_group.csv` - **DATA/DOC/RUN/SOURCE CODE** as individually named in the Data Warehouse folder.
- `Data Warehouse/Data_warehouse_catalogue.txt` - **DOC**: warehouse catalogue and known gaps.
- `Data Warehouse/clean_activities.py` - **GENERATOR/RUN**: rebuilds activity tables.
- `Data Warehouse/Clean_locations_grid.py` - **GENERATOR/RUN**: rebuilds location/grid tables.
- `Data Warehouse/clean_reg_projects.py` - **GENERATOR/RUN**: rebuilds REG project tables.
- `Data Warehouse/Clean_reg_projects.py` - **GENERATOR/RUN**: rebuilds REG project tables; duplicate filename spelling version.
- `Data Warehouse/clean_zoning.py` - **GENERATOR/RUN**: rebuilds zoning tables.
- `Data Warehouse/check_warehouse.py` - **TEST/RUN**: verifies warehouse key integrity.

### Oracle PL/SQL

- `PLSQL/` - Oracle 21c owner code, roles, support tables, triggers, procedures and console.
- `PLSQL/Advisor_support/00_drop_support_tables.sql` - **RUN**: drops support tables.
- `PLSQL/Advisor_support/01_support_tables.sql` - **RUN**: creates advisor support tables.
- `PLSQL/Advisor_support/02_support_seed.sql` - **RUN/DATA**: seeds tools, errors, notices, reasons and examples.
- `PLSQL/Advisor_support/advisor_capability_catalogue.txt` - **DOC**: tool and support capability catalogue.
- `PLSQL/Advisor_support/all_in_one_support.sql` - **RUN**: combined support-layer build.
- `PLSQL/Advisor_support/gen_advisor_support.py` - **GENERATOR**: generates support SQL.
- `PLSQL/Business_rules/05_business_rules.sql` - **RUN/DATA**: creates/seeds `business_rule`.
- `PLSQL/Business_rules/business_rules_register.txt` - **DOC**: register of BR01-BR34.
- `PLSQL/Business_rules/gen_business_rules.py` - **GENERATOR**: generates business-rule SQL.
- `PLSQL/Contributions/30_contribution_tables.sql` - **RUN**: creates contribution/audit/admin-scope tables.
- `PLSQL/Contributions/36_test_contribution.sql` - **TEST**: contribution tests.
- `PLSQL/Packages/10_pkg_errors.sql` - **RUN/SOURCE CODE**: creates `PKG_ERRORS`.
- `PLSQL/Packages/11_pkg_resolve.sql` - **RUN/SOURCE CODE**: creates `PKG_RESOLVE`.
- `PLSQL/Packages/20_pkg_advisor.sql` - **RUN/SOURCE CODE**: creates `PKG_ADVISOR`.
- `PLSQL/Packages/40_test_check_activity.sql` - **TEST**: checks activity verdict behavior.
- `PLSQL/Packages/all_in_one_plsql.sql` - **RUN**: combined core package build.
- `PLSQL/Procedures/50_admin_table.sql` - **RUN/DATA**: creates `admin_table`.
- `PLSQL/Procedures/51_pkg_contrib.sql` - **RUN/SOURCE CODE**: creates contribution procedures package.
- `PLSQL/Procedures/52_pkg_admin.sql` - **RUN/SOURCE CODE**: creates admin procedures package.
- `PLSQL/Procedures/53_grants_step5.sql` - **RUN**: grants contribution/admin package access.
- `PLSQL/Procedures/56_test_procedures.sql` - **TEST**: contribution/admin procedure tests.
- `PLSQL/Procedures/all_in_one_procedures.sql` - **RUN**: combined procedures build.
- `PLSQL/Tools/60_answer_template.sql` - **RUN/DATA**: creates answer templates.
- `PLSQL/Tools/61_pkg_tools.sql` - **RUN/SOURCE CODE**: creates `PKG_TOOLS`.
- `PLSQL/Tools/62_pkg_render.sql` - **RUN/SOURCE CODE**: creates `PKG_RENDER`.
- `PLSQL/Tools/63_update_ai_tool.sql` - **RUN/DATA**: updates AI tool catalogue.
- `PLSQL/Tools/64_grants_step6.sql` - **RUN**: grants tools/render execute privileges.
- `PLSQL/Tools/66_test_tools.sql` - **TEST**: tools/renderer tests.
- `PLSQL/Tools/all_in_one_tools.sql` - **RUN**: combined tools build.
- `PLSQL/Triggers/40_new_objects.sql` - **RUN**: creates settings/sequences and E016-E027/N008.
- `PLSQL/Triggers/41_pkg_trg_util.sql` - **RUN/SOURCE CODE**: trigger utility/audit package.
- `PLSQL/Triggers/42_triggers_contribution.sql` - **RUN/SOURCE CODE**: contribution validation/review triggers.
- `PLSQL/Triggers/43_triggers_audit.sql` - **RUN/SOURCE CODE**: audit triggers.
- `PLSQL/Triggers/44_triggers_data.sql` - **RUN/SOURCE CODE**: source-tag, protection and guest data triggers.
- `PLSQL/Triggers/46_test_triggers.sql` - **TEST**: trigger tests.
- `PLSQL/Triggers/all_in_one_triggers.sql` - **RUN**: combined trigger build.
- `PLSQL/Users roles and access/20_dba_roles_accounts.sql` - **RUN**: creates Oracle roles/accounts as `SYSTEM`.
- `PLSQL/Users roles and access/24_test_session.sql` - **TEST**: session-context tests.
- `PLSQL/Users roles and access/25_test_as_accounts.sql` - **TEST**: cross-account privilege tests.
- `PLSQL/Users roles and access/all_in_one_users.sql` - **RUN**: creates app users, session package and grants.
- `PLSQL/Console/70_pkg_console.sql` - **RUN/SOURCE CODE**: creates `PKG_CONSOLE`.
- `PLSQL/Console/71_grants_step7.sql` - **RUN**: grants final console access.
- `PLSQL/Console/76_test_console.sql` - **TEST**: console tests.
- `PLSQL/Console/77_demo_script.sql` - **DOC/RUN**: SQL demo sequence.
- `PLSQL/Console/78_update_business_rules.sql` - **RUN/DATA**: updates BR25/BR27/BR29/BR34 status/text.
- `PLSQL/Console/README_run_order.txt` - **DOC**: PLSQL run order and demo steps.
- `PLSQL/Console/all_in_one_console.sql` - **RUN**: combined console build.

### Website and bridge

- `Frontend/advisor-web/` - Node website, local bridge and tests.
- `Frontend/advisor-web/.env` - **DATA**: local environment settings; secret values are not reproduced here.
- `Frontend/advisor-web/.env.example` - **DATA/DOC**: environment setting names and sample mock defaults.
- `Frontend/advisor-web/.gitignore` - **DOC/SOURCE CODE**: Git ignore rules.
- `Frontend/advisor-web/package.json` - **RUN/SOURCE CODE**: npm scripts and dependencies.
- `Frontend/advisor-web/package-lock.json` - **DATA**: locked npm dependency graph.
- `Frontend/advisor-web/README.md` - **DOC**: setup, modes, routes and test instructions.
- `Frontend/advisor-web/mock/errors.json` - **DATA**: mock app errors.
- `Frontend/advisor-web/mock/history.json` - **DATA**: mock change history.
- `Frontend/advisor-web/mock/pending.json` - **DATA**: mock pending contributions.
- `Frontend/advisor-web/mock/schema.json` - **DATA**: mock editable schema.
- `Frontend/advisor-web/mock/tools.json` - **DATA**: mock tool catalogue.
- `Frontend/advisor-web/mock/answers/check_activity.json` - **DATA**: representative check activity answer.
- `Frontend/advisor-web/server/server.js` - **SOURCE CODE/RUN**: HTTP server and routes.
- `Frontend/advisor-web/server/oracle.js` - **SOURCE CODE**: Oracle pools and package calls.
- `Frontend/advisor-web/server/render-input.js` - **SOURCE CODE**: pasted SQL/JSON translation.
- `Frontend/advisor-web/server/templates.js` - **SOURCE CODE**: answer rendering templates.
- `Frontend/advisor-web/server/picker/rules.js` - **SOURCE CODE**: rules-based tool picker.
- `Frontend/advisor-web/server/picker/llm.js` - **SOURCE CODE**: Groq tool picker.
- `Frontend/advisor-web/server/picker/normalize.js` - **SOURCE CODE**: picker result/parameter normalisation.
- `Frontend/advisor-web/web/index.html` - **SOURCE CODE**: Ask page.
- `Frontend/advisor-web/web/contribute.html` - **SOURCE CODE**: contribution page.
- `Frontend/advisor-web/web/admin.html` - **SOURCE CODE**: administrator page.
- `Frontend/advisor-web/web/help.html` - **SOURCE CODE**: help/tools page.
- `Frontend/advisor-web/web/css/styles.css` - **SOURCE CODE**: shared web styles.
- `Frontend/advisor-web/web/js/app.js` - **SOURCE CODE**: Ask interactions.
- `Frontend/advisor-web/web/js/contribute.js` - **SOURCE CODE**: contribution interactions.
- `Frontend/advisor-web/web/js/admin.js` - **SOURCE CODE**: admin interactions.
- `Frontend/advisor-web/web/js/help.js` - **SOURCE CODE**: help-page interactions.
- `Frontend/advisor-web/web/js/answer-context.js` - **SOURCE CODE**: answer case context.
- `Frontend/advisor-web/web/js/answer-details.js` - **SOURCE CODE**: answer trace/detail UI.
- `Frontend/advisor-web/web/js/trace-ui.js` - **SOURCE CODE**: trace display/copy UI.
- `Frontend/advisor-web/tools/mock_groq_fetch.js` - **TEST**: mock Groq HTTP responses.
- `Frontend/advisor-web/tools/test_answer_context.js` - **TEST**: answer context behavior.
- `Frontend/advisor-web/tools/test_answer_details.js` - **TEST**: answer detail rendering.
- `Frontend/advisor-web/tools/test_groq.js` - **TEST**: Groq parser/client behavior.
- `Frontend/advisor-web/tools/test_live.js` - **TEST**: live Oracle checklist.
- `Frontend/advisor-web/tools/test_llm_route.js` - **TEST**: LLM route behavior.
- `Frontend/advisor-web/tools/test_mock_suite.js` - **TEST**: primary mock suite.
- `Frontend/advisor-web/tools/test_phase1.js` - **TEST**: phase 1 behavior.
- `Frontend/advisor-web/tools/test_phase2.js` - **TEST**: contributions behavior.
- `Frontend/advisor-web/tools/test_phase3.js` - **TEST**: admin behavior.
- `Frontend/advisor-web/tools/test_phase5.js` - **TEST**: later UI/API behavior.
- `Frontend/advisor-web/tools/test_picker_rules.js` - **TEST**: rules picker behavior.
- `Frontend/advisor-web/tools/test_render_route.js` - **TEST**: render-route behavior.
- `Frontend/advisor-web/tools/test_trace.js` - **TEST**: trace behavior.
- `Frontend/advisor-web/tools/test_trace_ui.js` - **TEST**: trace UI behavior.
- `Frontend/advisor-web/tools/test_try_tools.js` - **TEST**: direct tool picker tests.
- `Frontend/advisor-web/tools/tricky_questions.json` - **DATA**: difficult picker questions.
- `Frontend/advisor-web/tools/try_batch.js` - **RUN/TEST**: batch picker-only questions.
- `Frontend/advisor-web/tools/try_common.js` - **SOURCE CODE/RUN**: shared try/test helpers.
- `Frontend/advisor-web/tools/try_question.js` - **RUN/TEST**: one question through the picker.
- `Frontend/advisor-web/node_modules/` - **SOURCE CODE**: installed third-party dependencies; contents are dependency distribution files, not project implementation. It contains `dotenv/` and `oracledb/` package trees plus the npm package-lock metadata. Specific generated package files include package documentation, JavaScript implementation files, native binaries for supported platforms, examples, type declarations and license files.
- `Frontend/advisor-web/node_modules/.package-lock.json` - **DATA**: dependency lock metadata.
- `Frontend/advisor-web/node_modules/dotenv/` - **SOURCE CODE**: installed dotenv package and documentation.
- `Frontend/advisor-web/node_modules/oracledb/` - **SOURCE CODE**: installed Oracle Node.js driver package, examples, implementation and native binaries.

### Proposal and docs

- `Frontend/Proposal/20251SEN473_Girumugisha_Uwurukundo_Leonce_Proposal.pdf` - **DOC**: project proposal PDF.
- `Frontend/docs/` - documentation directory created for this catalogue.
- `Frontend/docs/CATALOGUE.md` - **DOC**: this complete repository catalogue.

## 2. Run order

### Empty Oracle database to warehouse

1. As `SYSTEM` on XEPDB1, edit and run `SQL/00_create_user.sql` if no existing schema is used. It creates the `outage_dw` schema user and grants session/table/view/sequence/procedure/trigger/type creation privileges.
2. Connect to XEPDB1 as `outage_dw`.
3. Run `SQL/all_in_one.sql` with SQL Developer Run Script (F5). It builds/drops and recreates the warehouse, loads 5,011 rows, verifies 23 row counts and business checks, and creates `v_sector_group_verdict`.
4. Alternative manual order: `00_drop_tables.sql`, `01_create_tables.sql`, `02_load_data.sql`, `03_verify.sql`, `04_views.sql`.

The warehouse result: 23 tables, 28 foreign keys, 5,011 rows and one view. `03_verify.sql` expects 23 PASS row-count lines plus PASS business checks; `04_views.sql` expects 4,992 view rows.

### Warehouse owner to PLSQL system

The repository owner account named throughout the PLSQL scripts is `EKDEV`. The PLSQL README does not give every account or exact preceding support-file sequence, so the exact lower-level SQL stage is split below from evidence in scripts.

1. Run warehouse scripts in `EKDEV`/the project owner account if `outage_dw` is not the owner. The PLSQL scripts are then run in `EKDEV` unless a file states `SYSTEM`.
2. Run support data: `PLSQL/Advisor_support/00_drop_support_tables.sql`, `01_support_tables.sql`, `02_support_seed.sql`, or `all_in_one_support.sql`.
3. Run contribution tables: `PLSQL/Contributions/30_contribution_tables.sql`.
4. Run core PLSQL packages: `PLSQL/Packages/all_in_one_plsql.sql`, or the numbered package files.
5. Run `PLSQL/Users roles and access/20_dba_roles_accounts.sql` as `SYSTEM` to create roles/accounts.
6. Run `PLSQL/Users roles and access/all_in_one_users.sql` as `EKDEV`.
7. Run `PLSQL/Triggers/all_in_one_triggers.sql`.
8. Run `PLSQL/Procedures/all_in_one_procedures.sql`.
9. Run `PLSQL/Tools/all_in_one_tools.sql`.
10. Run `PLSQL/Console/70_pkg_console.sql`, `71_grants_step7.sql`, then `78_update_business_rules.sql`.

The PLSQL README's listed sequence is:

1. warehouse and support scripts;
2. `all_in_one_triggers.sql`;
3. `all_in_one_procedures.sql`;
4. `all_in_one_tools.sql`;
5. `70_pkg_console.sql`;
6. `71_grants_step7.sql`;
7. trigger tests (45 checks);
8. procedure tests (31 checks);
9. tool tests (zero failed);
10. console tests (zero failed);
11. business-rule update.

Completeness: `README_sql_stage.txt` is complete for the warehouse. `PLSQL/Console/README_run_order.txt` is incomplete as a general build guide because it says “warehouse and support scripts” without listing the exact files/users/which account runs each package file. The complete package sequence must be assembled from the numbered/all-in-one scripts and comments. No Docker run script or Docker Compose file was found.

### Website

Run only after Oracle setup is complete. From `advisor-web/`, copy `.env.example` to `.env`, install npm dependencies and run `npm start`/`npm run dev`; `npm test` starts an isolated mock suite. Live Oracle/LLM features require explicitly configured environment settings and are not run by mock tests.

## 3. Data catalogue

### Warehouse reference data

| Table | Purpose | Key columns | Rows |
|---|---|---|---:|
| `activity_category` | Six activity categories | `category_code` | 6 |
| `activity_scale` | Four size classes and observed peak-kW ranges | `scale_code` | 4 |
| `activity_subcategory` | 318 category/subcategory pairs | `subcategory_id`; FK `category_code` | 318 |
| `district` | 30 districts and census facts | `district_id` | 30 |
| `sector` | 416 sectors | `sector_id`; FK `district_id` | 416 |
| `sector_alias` | Alternative sector names/nicknames | `alias_id`, `sector_id`, `alias_key` | not documented in warehouse catalogue |
| `station` | 38 grid nodes/plants/substations | `station_id` | 38 |
| `station_alias` | Station spelling/old-name aliases | `station_alias_id` or as defined in script | 42 |
| `zone` | 13 land-use zone types | `zone_code` | 13 |
| `zoning_group` | 12 activity zoning groups | `zoning_group_code` | 12 |
| `activity` | 1,000 electricity-consuming activities | `activity_id`; FKs category/subcategory/scale/zoning group | 1,000 |
| `grid_line` | 38 transmission-line features | `grid_line_id` or line key; station FKs | 38 |
| `sector_station` | nearest stations and distances for sectors | `sector_id`; station FKs | 416 |

The table name `sector_alias` is present in the warehouse PL/SQL and trigger code. Its SQL warehouse CSV row count was not stated by `Data_warehouse_catalogue.txt` or `03_verify.sql`; therefore the row count is “not found in the repository”.

### Warehouse zoning and model data

| Table | Purpose | Key columns | Rows |
|---|---|---|---:|
| `zone_rule` | Zone/group rule status and condition | `rule_id`; FKs zone/group | 156 |
| `sector_zoning` | Assumed dominant zone/basis/confidence for each sector | `sector_id`; FK dominant zone | 416 |
| `sector_zone` | Zones assumed present in sectors | `sector_id, zone_code` | 1,530 |
| `model_run` | Model run identity | `run_id` | 1 |
| `model_parameter` | Assumptions for a model run | `run_id, parameter_name` | 22 |
| `sector_load_result` | Modelled sector demand/loads | `sector_id, run_id` | 416 |
| `station_load_result` | Modelled station load, headroom, status and fit count | `run_id, station_id` | 32 |

### Warehouse REG project data

| Table | Purpose | Key columns | Rows |
|---|---|---|---:|
| `reg_project` | REG project master data | `project_id` | 38 |
| `project_line` | Project line length/voltage | `project_id, line...?` | 17 |
| `project_capacity` | Plant/substation capacities and meanings | `capacity_id`; FKs project/station | 23 |
| `project_output` | Access-programme connections/households/km | `project_id/output?` | 27 |

The exact key names for `project_line` and `project_output` beyond their project foreign keys are “not found in the repository” in the warehouse catalogue.

### Warehouse views

| View | Purpose |
|---|---|
| `v_sector_group_verdict` | For every sector and zoning group, returns the best zoning status and allowed zones. Logic ranks Permitted as 1, Conditional as 2 and Prohibited as 3, then selects the minimum rank. It is documented to contain 4,992 rows. |

### PLSQL advisor support tables

| Table | Purpose | Key columns |
|---|---|---|
| `ai_tool` | Seven approved database tools selectable by the AI | `tool_id`; unique `tool_name` |
| `ai_tool_param` | Parameters for each tool | `tool_id, param_name` |
| `ai_tool_example` | Example questions/phrases for each tool | `example_id`; FK `tool_id` |
| `ai_tool_error` | Errors allowed for each tool | `tool_id, error_code` |
| `app_error` | Friendly E001-E027 error catalogue | `error_code` |
| `app_notice` | Standing N001-N008 notices | `notice_code` |
| `app_reason` | Verdict reason codes and ALLOWS/CONDITION/BLOCKS effect | `reason_code` |
| `request_log` | Logged questions, tool, parameters, status, verdict and result | `request_id` |
| `answer_template` | Text templates for tool outcomes and errors | `template_id`; unique tool/variant |

### PLSQL users and contributions

| Table | Purpose | Key columns |
|---|---|---|
| `app_user` | GUEST/ADMIN application identities | `user_id`; unique `user_name` |
| `contributable_table` | Tables and key columns allowed for guest contributions | `table_name` |
| `contributable_column` | Allowed guest columns and validation rules | `table_name, column_name` |
| `admin_scope` | Administrator insert/update scope | `table_name, column_name` |
| `admin_table` | Tables an administrator may touch and their keys | `table_name` |
| `contribution` | Pending/applied/reviewed guest contributions | `contribution_id` |
| `change_history` | Append-only important change and review history | `history_id` |
| `app_setting` | Numeric operational settings | `setting_name` |
| `business_rule` | BR01-BR34 register entries | `rule_id` |

### Sequences and settings

- `seq_sector_alias_id`: starts at 1000, increments by 1.
- `seq_activity_guest`: starts at 1001, increments by 1.
- `app_setting.guest_submissions_per_hour`: 10.
- `app_setting.admin_edits_per_hour`: 30.
- Oracle identity sequences: `request_log.request_id`, `contribution.contribution_id`, `change_history.history_id`, `app_user.user_id` are generated by identity columns.
- `app_setting` also contains setting descriptions; no other numeric settings were found.

## 4. Data sources and quality

### Sources

- District data: NISR PHC5 2022 Tables 60 and 75 plus geoBoundaries ADM2.
- Sector population/area/boundary data: census and geoBoundaries ADM3.
- Sector density and density class: derived from population and area.
- Activity values: AI-simulated equipment ratings; the first 100 and later 900 batches are simulated, not measured Rwandan data.
- Zoning: density-based simulated rules plus published-pattern assumptions; no official zoning plan was available.
- Grid: 2004 IBRD-derived transmission network map and later REG project page extracts.
- Station coordinates: derived from line drawings, not surveyed.
- REG project values: AI-extracted from real REG project pages, then limited page checks; several meanings/values remain open.
- Station and sector model outputs: Python/model estimates.

### Source tag values

The warehouse catalogue defines `SOURCE` as real data, `DERIVED` as computed from real data and `SIMULATED` as AI/rule-made/not official. Additional tags seen in PLSQL/data files are:

- `SOURCE population/area/boundary; DERIVED density and class`
- `SOURCE reg.rw page, AI-extracted`
- `SIMULATED-AI`
- `SIMULATED-RULES`
- `COMPUTED`
- `AI_SUGGESTED unverified`
- `GUEST_UNVERIFIED`
- `GUEST_VERIFIED`
- `ADMIN_ADDED`
- `REPORTED_SECONDARY` / evidence level text on some zoning rules
- `UNVERIFIED` for the national peak parameter

No other closed source-tag list is defined in the repository files.

### Known gaps and assumptions

- All zoning is simulated; answers are sector-level, not plot-level.
- The 185.16 MW national peak came from a search snippet and is unverified; every scaled load/capacity result depends on it.
- The grid is the 2004 map. REG project substations and later lines are not fully represented (including Mont Kigali, Gahanga, Gasogi, Kilinda and others).
- Station coordinates are derived, not surveyed.
- Station capacity is estimated, not a confirmed national or REG station figure.
- Activities have AI-simulated peak loads, including 8 loads above 1,500 kW in the first 100 and 168 “Continuous” records with fewer than 24 hours.
- P030 Kigali Ring II 4.5 MVA remains open/needs page check.
- P011/P012 share 62 km and P009/P014 share 119 km as stated scopes.
- Protected-area data was not collected; ENV zoning is an assumption.
- Boundary polygon files and licence/attribution should be checked before publication.
- Place aliases and censuses can contain old names, repeated sector names and fuzzy name matches.
- The data lake notes unresolved or raw issues: stray backslashes, glued records, no header in `activities_vs_consumption.txt`, repeated activity names, encoding damage in REG project extracts, mixed census rows, capitalisation inconsistencies and possible Ruzizi alias mismatches.
- Sector assignment uses straight-line nearest-station distance, not real feeder layout.
- Zoning group assignment uses keyword rules and is debatable for a few activities.
- “Permitted” means permitted somewhere in an assumed sector zone, not at a specific plot.

## End of Part 1

Part 1 summary:
- Repository map, warehouse and PLSQL stages are catalogued from read-only file inspection.
- Run order and row-count documentation are recorded, including Oracle user and account details.
- Warehouse, support, contribution, user and settings tables are listed with documented keys and counts.
- Data provenance, source tags and known gaps are separated from verified or simulated claims.