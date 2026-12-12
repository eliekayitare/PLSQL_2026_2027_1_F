# CourtIQ – Basketball Analytics and Coaching Decision Support System

**Student:** Karuranga Davy Karl  
**Student ID:** 29197  
**Group:** F  
**Course:** INSY 8311 – Database Development with PL/SQL  
**Lecturer:** Elie Kayitare

## 1. Project overview

CourtIQ is a basketball analytics and coaching decision support system that uses historical NBA statistics to help coaches and team analysts understand player performance, compare teams, identify performance concerns and prepare tactical plans. Oracle Database and PL/SQL provide the data storage, business rules, analytics and prediction logic. A Python Streamlit application provides an interactive interface, while Google Gemini explains statistical results and generates coaching suggestions based on the supplied database context.

## 2. Problem statement

Basketball coaches and analysts need to review large amounts of player and team statistics before making decisions. Manually comparing performance, identifying weaknesses and preparing strategies can be time-consuming. CourtIQ brings these tasks into one system and helps users turn historical statistics into practical coaching information.

## 3. Proposed solution and workflow

1. Import historical NBA box-score data into Oracle staging tables.
2. Clean and load the data into the relational database.
3. Use SQL and PL/SQL to calculate statistics, enforce business rules and estimate future scoring.
4. Display team and player information through the Streamlit application.
5. Send relevant database results to Gemini for explanations and tactical recommendations.
6. Allow users to save tactical plans and performance alerts in Oracle for later review.
7. Record selected status changes in the audit history.

## 4. Main features

- Team and player performance analysis, including points, rebounds, assists, turnovers and shooting statistics.
- Team comparison and AI-generated offensive and defensive tactical plans.
- Performance alerts for high turnovers, high playing time and low shooting efficiency.
- AI recommendations explaining flagged performance indicators.
- Game points prediction using Moving Average and Weighted Moving Average methods.
- CourtIQ AI Assistant for natural-language questions about NBA teams and players, including recent recorded games.
- Saving tactical plans and performance alerts to Oracle and viewing saved records.
- PL/SQL role checks, input validation, exception handling and audit triggers.
- Downloading a generated tactical report from the application.

## 5. Technologies used

| Technology | Purpose |
| --- | --- |
| Oracle Database / XEPDB1 | Relational database and data storage |
| SQL and PL/SQL | Data processing, analytics, predictions, validation and business rules |
| Oracle SQL Developer | Database development and testing |
| Python 3.13 | Application and database integration |
| Streamlit | Interactive web interface |
| python-oracledb | Python connection to Oracle |
| Google Gemini API | Natural-language answers and coaching explanations |
| Git and GitHub | Source control and project submission |

## 6. Dataset

The project includes `nba_box_scores.csv`, a historical NBA box-score dataset containing game and player statistics. The data is imported, cleaned and organized into relational tables before being used for analytics. The application uses the records available in the database rather than a live NBA statistics feed.

The original external dataset provider and download URL should be confirmed from the original dataset source before citing it in the final report.

## 7. Project structure

```text
Court IQ/
├── 01_create_tables.sql
├── 02_basketball_tables.sql
├── 03_alerts_history.sql
├── 04_staging_tables.sql
├── 06_data_cleaning.sql
├── 07_clean_load.sql
├── 08_load_players.sql
├── 09_load_teams.sql
├── 10_load_games.sql
├── 11_complete_data_loading.sql
├── 12_business_rules.sql
├── 13_triggers_audit.sql
├── 14_basketball_analytics.sql
├── 15_performance_prediction.sql
├── 16_ask_courtiq.sql
├── 17_system_testing.sql
├── 18_final_analytics.sql
├── 19_security.sql
├── courtiq_project.sql
├── final_verification_courtiq_project.sql
├── nba_box_scores.csv
├── README.md
└── Application/
    ├── courtiq_ai.py
    ├── requirements.txt
    ├── .env.example
    ├── .gitignore
    ├── test_ai_analysis.py
    ├── test_connection.py
    ├── test_data.py
    ├── test_gemini.py
    ├── test_oracle.py
    ├── test_plsql.py
    └── test_save.py
```

## 8. Database implementation

The database includes tables for teams, players, games, player game statistics, application users, roles, tactical plans, performance alerts, coaching decisions and audit history.

### PL/SQL packages

| Package | Purpose |
| --- | --- |
| `COURTIQ_ANALYTICS` | Team reports and top scorer analysis |
| `COURTIQ_PREDICTION` | Points prediction and comparison of prediction methods |
| `COURTIQ_QUESTIONS` | Database-based basketball questions |
| `COURTIQ_RULES` | User selection, role checks, tactical plan creation, alert creation and account status management |

The standalone `CLEAN_NBA_DATA` procedure supports data cleaning.

### Triggers

- `TRG_GAME_RULES` – validates game records.
- `TRG_PLAYER_STATS_RULES` – validates player statistics.
- `TRG_PERFORMANCE_ALERT_RULES` – validates alert information.
- `TRG_TACTICAL_PLAN_RULES` – enforces tactical plan rules.
- `TRG_PLAN_STATUS_AUDIT` – records tactical plan status changes.
- `TRG_USER_STATUS_AUDIT` – records user account status changes.

### Application roles

| Role | Main responsibility |
| --- | --- |
| Administrator | Manage user account status and create performance alerts |
| Coach | Create tactical plans |
| Team Analyst | Create performance alerts and support performance analysis |

The PL/SQL package checks selected user roles and account status before protected operations. This is a demonstration of application-level authorization, not a production password authentication system.

## 9. Installation and execution

### Prerequisites

- Oracle Database with an accessible pluggable database (the development environment used XEPDB1).
- Oracle SQL Developer.
- Python 3.13 and pip.
- A valid Google Gemini API key and internet connection for AI features.

### Database setup

1. Create or select an Oracle schema for CourtIQ and connect to it in SQL Developer.
2. Review and execute the table creation scripts `01` through `04` in order.
3. Import `nba_box_scores.csv` into the staging table using SQL Developer's data import feature, matching the CSV columns to the staging table columns. There is no numbered `05` script in the repository listing.
4. Review and execute the cleaning and loading scripts `06` through `11` in their numbered order, checking the results and avoiding duplicate imports.
5. Install the business rules, triggers, analytics, prediction and question packages using scripts `12` through `16`.
6. Review `18_final_analytics.sql` and `19_security.sql` and apply the required definitions. Use the correct Oracle account for any privileged statements.
7. Review `17_system_testing.sql` before running it, since testing may modify data. Run `final_verification_courtiq_project.sql` to check the database installation.

These instructions describe the development workflow. The SQL files should be reviewed for dependencies, account privileges and existing objects before running them on a new or existing database.

### Python application setup

Open a terminal in the `Court IQ` folder and run the following commands in Windows PowerShell:

```powershell
cd Application
py -3.13 -m pip install -r requirements.txt
Copy-Item .env.example .env
```

Only copy the example if a local `.env` file does not already exist. Open `.env` locally and replace the placeholders with your own credentials:

```dotenv
GEMINI_API_KEY=your_gemini_api_key
DB_USER=your_oracle_username
DB_PASSWORD=your_oracle_password
DB_DSN=localhost:1521/XEPDB1
```

Keep the actual `.env` file private. Do not commit database passwords or API keys to GitHub.

Check the Oracle connection and launch the application:

```powershell
py -3.13 test_oracle.py
py -3.13 -m streamlit run courtiq_ai.py
```

Open `http://localhost:8501` in a browser if Streamlit does not open it automatically.

## 10. Prediction methods and results

CourtIQ compares two statistical methods using Mean Absolute Error (MAE). A lower MAE indicates a smaller average absolute prediction error on the tested data.

| Prediction method | MAE (points) | Tested observations (reported as games) |
| --- | ---: | ---: |
| Moving Average | 11.62 | 2,554 |
| Weighted Moving Average | 11.84 | 2,554 |

The Moving Average method produced the lower MAE in the recorded test and was selected by the prediction package. Example prediction outputs were 108.33 points for the Los Angeles Lakers and 94.67 points for the Atlanta Hawks. These are historical-data-based estimates, not guaranteed future scores. Gemini explains the prediction output; the underlying calculations are performed by the database prediction package.

## 11. Testing and verification

The following results were observed during project development:

| Test | Observed result |
| --- | --- |
| PL/SQL object compilation | 15 listed objects were valid, including four packages, four package bodies, one procedure and six triggers |
| Trigger status | All six triggers were enabled |
| Analyst attempts to create tactical plan | Rejected with ORA-20002 |
| Coach attempts to create performance alert | Rejected with ORA-20002 |
| Unknown user selection | Rejected with ORA-20004 |
| Negative player points | Rejected by player statistics trigger |
| Same home and away team | Rejected by game rules trigger |
| Blank alert message | Rejected by performance alert trigger |
| Tactical plan status change | Audit entry generated for DRAFT to APPROVED |
| User status change | Audit entry generated for ACTIVE to INACTIVE |
| Rollback verification | All three test users returned to ACTIVE and tactical plan 3 returned to DRAFT |
| Tactical plan storage | New plan appeared in Oracle query results |
| Performance alert storage | Five alert records were displayed in Oracle during testing |
| AI assistant | Returned team-specific statistics and a response to a recent-games question |
| Game prediction | Database prediction and method comparison displayed successfully in the application |

The role and trigger errors above were expected outcomes of negative tests. The temporary audit test changes were rolled back after verification. The screenshots demonstrate observed behavior, not an independent accuracy or security audit.

## 12. Limitations and future improvements

- Results depend on the historical data available in Oracle and are not live NBA updates.
- AI-generated recommendations require human review and may contain errors or unsupported interpretations.
- Prediction methods estimate scoring and do not guarantee game outcomes.
- Performance alerts identify indicators for review rather than confirmed performance or medical problems.
- The demonstration role-selection mechanism could be extended with secure authentication and stronger database privilege separation.
- Future versions could incorporate automated data updates, richer visualizations and additional validated prediction methods.

## 13. Conclusion

CourtIQ demonstrates how a relational database, PL/SQL business logic, statistical analysis and an AI-enabled interface can work together to support basketball coaching decisions. Oracle remains the main source of stored data and business rules, while the application makes the information easier to access and interpret.


## 14. System Screenshots

### 14.1 Database Implementation

**1. Database Tables**

The 15 tables created in the CourtIQ Oracle database.

![Database Tables](court%20iq%20screenshots/01%20database%20tables.png)

**2. Loaded Data**

Verification of the NBA dataset successfully loaded into Oracle.

![Loaded Data](court%20iq%20screenshots/02%20loaded%20data.png)

**3. PL/SQL Objects**

Verification that the PL/SQL packages, package bodies, procedure and triggers are valid.

![PLSQL Objects](court%20iq%20screenshots/03%20plsql%20objects.png)

**4. Enabled Triggers**

Verification that all six database triggers are enabled.

![Enabled Triggers](court%20iq%20screenshots/04%20enabled%20triggers.png)

### 14.2 Security and Business Rules

**5. Users and Roles**

The Administrator, Coach and Team Analyst roles.

![Users and Roles](court%20iq%20screenshots/05%20users%20and%20roles.png)

**6. Access Denied**

Verification that an analyst cannot create a tactical plan.

![Access Denied](court%20iq%20screenshots/06%20access%20denied.png)

**7. Data Validation**

The database rejects negative player statistics.

![Data Validation](court%20iq%20screenshots/07%20data%20validation.png)

**8. Game Validation**

The database prevents a team from playing against itself.

![Game Validation](court%20iq%20screenshots/08%20game%20validation.png)

**9. Alert Validation**

The database rejects performance alerts with missing messages.

![Alert Validation](court%20iq%20screenshots/09%20alert%20validation.png)

### 14.3 Audit History

**10. Tactical Plan Audit**

Automatic recording of tactical plan status changes.

![Tactical Plan Audit](court%20iq%20screenshots/10%20tactical%20plan%20audit.png)

**11. User Status Audit**

Automatic recording of user account status changes.

![User Status Audit](court%20iq%20screenshots/11%20user%20status%20audit.png)

### 14.4 PL/SQL Analytics and Prediction

**12. Prediction Methods**

Comparison of Moving Average and Weighted Moving Average using Mean Absolute Error.

![Prediction Methods](court%20iq%20screenshots/12%20prediction%20methods.png)

**13. Game Prediction**

Prediction of the Los Angeles Lakers' next-game scoring using historical data.

![Game Prediction](court%20iq%20screenshots/13%20game%20prediction.png)

**14. Team Performance Report**

Team statistics, weakness assessment and coaching recommendations generated through PL/SQL.

![Team Performance Report](court%20iq%20screenshots/14%20team%20performance%20report.png)

**15. Top Scorers**

The ten leading scorers based on average points per game in the stored dataset.

![Top Scorers](court%20iq%20screenshots/15%20top%20scorers.png)

### 14.5 CourtIQ Application

**16. Application Dashboard**

The main dashboard displaying the Oracle connection status and NBA database statistics.

![Application Dashboard](court%20iq%20screenshots/16%20application%20home.png)

**17. Player Analysis**

Individual player statistics and AI-generated performance analysis.

![Player Analysis](court%20iq%20screenshots/17%20player%20analysis.png)

**18. Team Analysis**

AI-generated team performance reports identifying strengths, weaknesses and contributing players.

![Team Analysis](court%20iq%20screenshots/18%20team%20analysis.png)

**19. Tactical Plans**

Team comparison and AI-generated tactical recommendations based on coaching objectives.

![Tactical Plans](court%20iq%20screenshots/19%20tactical%20plans.png)

**20. Performance Alerts**

Identification of performance concerns and AI-generated recommendations.

![Performance Alerts](court%20iq%20screenshots/20%20performance%20alerts.png)

**21. Game Predictions**

Integration of PL/SQL scoring predictions and prediction method comparison into the application.

![Game Predictions](court%20iq%20screenshots/21%20game%20predictions.png)

**22. AI Assistant**

The Gemini-powered basketball assistant answering questions using the selected team's database context.

![AI Assistant](court%20iq%20screenshots/22%20ai%20assistant.png)

**23. Saved Records**

Retrieval of tactical plans and performance alerts previously stored in Oracle.

![Saved Records](court%20iq%20screenshots/23%20saved%20records.png)
