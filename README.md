# CarbonWatch RW – CO2 and Energy Monitor

**Student Name:** Nurssah Ufitinema  
**Student ID:** 29584  
**Course:** INSY 8311 – Database Development with PL/SQL

## 1. Project Overview

CarbonWatch RW is a database project that monitors CO2 emissions and energy data in Rwanda and other East African countries. It helps users understand emission trends and explore environmental data.

## 2. Problem Statement

Climate change is an important environmental challenge. Understanding CO2 emissions helps people make better decisions. This project uses a database system to organize, clean, analyze, and present CO2 data.

## 3. Project Objectives

- Store CO2 and energy data in an Oracle database.
- Clean and validate imported data.
- Monitor emission trends.
- Generate reports and alerts.
- Provide an AI assistant for questions about project data.

## 4. Main Features

- Dashboard for viewing CO2 and energy information.
- Data cleaning and validation.
- PL/SQL packages, procedures, functions, and triggers.
- Reports and data visualizations.
- AI assistant using Ollama.

## 5. Technologies Used

- Oracle Database 21c XE
- SQL and PL/SQL
- Python
- Streamlit
- Plotly
- Ollama with Llama 3.2

## 6. Project Structure

```text

│
├── CarbonWatch_SQL_Files/
│   └── SQL scripts
│
├── CarbonWatch_Website/
│   ├── .vscode/
│   └── app/
│       ├── app.py
│       └── requirements.txt
│
├── screenshots/
│   ├── dashboard.png
│   ├── data_cleaning.png
│   ├── database_tables.png
│   └── ai_assistant.png
│
└── README.md
```

## 7. Database Setup

1. Open Oracle SQL Developer.
2. Connect to the project database.
3. Open the `CarbonWatch_SQL_Files` folder.
4. Run the SQL scripts in the order provided in the folder.

## 8. How to Run the Website

Open PowerShell from the project root folder and run:

```powershell
cd CarbonWatch_Website/app
pip install -r requirements.txt
streamlit run app.py
```

The website will open in your browser.

## 9. AI Assistant

The project includes an AI assistant powered by Ollama and Llama 3.2. It helps users ask questions about the project data.

Make sure Ollama and the required Llama 3.2 model are installed before using the AI assistant.

## 10. Screenshots

Screenshots of the actual application and its results are included in the `screenshots/` folder.

### 10.1 Main Dashboard

![CarbonWatch Dashboard](screenshots/dashboard.png.png)

### 10.2 Data Cleaning

![Data Cleaning Results](screenshots/data_cleaning.png.png)

### 10.3 Database Tables

![CarbonWatch Database Tables](screenshots/database_tables.png.png)

### 10.4 AI Assistant

![CarbonWatch AI Assistant](screenshots/ai_assistant.png.png)

## 11. Results and Key Findings

The project uses Oracle Database and PL/SQL to organize and process CO2 and energy data.

Key findings:

- The system identifies missing and duplicate CO2 records during data cleaning.
- The dashboard helps users explore CO2 emission trends across countries.
- The system identifies unusual emission values for review.
- Reports and visualizations help users understand the available environmental data.

## 12. Prediction

The project provides a way to explore emission trends and predictions using the available project data and analysis.

## 13. Conclusion

CarbonWatch RW demonstrates how Oracle PL/SQL and Python can be used together to manage, process, and analyze environmental data.
