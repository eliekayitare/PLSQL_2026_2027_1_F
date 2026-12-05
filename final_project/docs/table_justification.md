# Why each table exists

Generated from the same text stored in the database with `COMMENT ON TABLE` (see `sql/11_documentation.sql`).

| Table | Why it exists |
|---|---|
| `roles` | The four user roles (admin, agronomist, cooperative manager, field agent). Every permission check starts here. |
| `app_users` | Everyone who can use the system, with role, language and ACTIVE or INACTIVE status (rule 1). |
| `districts` | Districts where sites are located. Scope for agronomists and field agents. |
| `cooperatives` | Cooperatives that own sites. Scope for cooperative managers (rule 2). |
| `cooperative_users` | Links each cooperative manager to their one cooperative so they only see their own data (rule 2). |
| `user_districts` | The districts each agronomist or field agent looks after. Decides who sees and who is called. |
| `crops` | Coffee and tea. Thresholds differ per crop. |
| `sites` | The 20 monitored places with coordinates, crop and cooperative. Weather is stored per site. |
| `crop_thresholds` | The limits per crop, weather variable and severity, set by agronomists (rules 4 and 7). |
| `weather_daily` | Cleaned daily weather for every site, about 43,780 rows. The main fact table for analysis. |
| `predictions` | Forecast values per site with the method used, to compare methods and raise predicted alerts. |
| `alerts` | One alert per crossed threshold, with severity, status and the value that caused it (rules 4 and 5). |
| `alert_actions` | What people did about an alert. At least one is needed before an alert can be resolved (rule 5). |
| `advisories` | Written advice linked to an alert. Must be approved by an agronomist before publishing (rule 6). |
| `message_templates` | Short messages per severity in Kinyarwanda, English and French for the phone tasks. |
| `contact_tasks` | Phone-call tasks for field agents and managers, with escalation when not done in time (rule 8). |
| `audit_log` | History: who changed what and when, for every important change and decision. |
| `stg_weather_json` | Staging: the raw JSON files exactly as downloaded, before any cleaning. |
| `stg_weather_raw` | Staging: the JSON unpacked into plain text rows, still uncleaned. |
| `ext_sites_raw` | External table: a live window onto the sites_raw.csv file, still uncleaned. |
| `load_report` | One line per loading step: rows read, loaded and rejected. |
| `rejected_rows` | Every row refused during loading, with the reason. Nothing is silently dropped. |
| `data_fixes` | Every row repaired during loading, with what was fixed. The counterpart of REJECTED_ROWS. |
