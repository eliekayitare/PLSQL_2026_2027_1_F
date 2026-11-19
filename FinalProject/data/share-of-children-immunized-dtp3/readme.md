# Share of one-year-olds vaccinated against diphtheria, tetanus and pertussis - Data package

This data package contains the data that powers the chart ["Share of one-year-olds vaccinated against diphtheria, tetanus and pertussis"](https://ourworldindata.org/grapher/share-of-children-immunized-dtp3?v=1&csvType=full&useColumnShortNames=false) on the Our World in Data website. It was downloaded on November 17, 2026.

### Active Filters

A filtered subset of the full data was downloaded. The following filters were applied:

## CSV structure

Each row is an observation for an entity (usually a country or region) at a timepoint.

- "Entity" — the name of the entity, e.g. "United States".
- "Code" — our internal entity code. For most countries this is the [ISO alpha-3](https://en.wikipedia.org/wiki/ISO_3166-1_alpha-3) code, e.g. "USA"; historical and other non-standard entities get a custom code.
- "Year" or "Day" — the timepoint. Annual data has a "Year" column holding an integer year; otherwise a "Day" column holds a date string in the form "YYYY-MM-DD".
- The final column is the data column — the time series that powers the chart. Downloaded with the "full data" option it corresponds to the time series below; with "only selected data visible in the chart" it is transformed depending on the chart type, so the correspondence may be less direct.


## Metadata.json structure

The .metadata.json file contains metadata about the data package. The "charts" key contains information to recreate the chart, like the title, subtitle etc. The "columns" key contains information about each of the columns in the csv, like the unit, timespan covered, citation for the data etc.

## How we process data at Our World in Data

Our World in Data is almost never the original producer of the data - almost all of the data we use has been compiled by others. If you want to re-use data, it is your responsibility to ensure that you adhere to the sources' license and to credit them correctly. Please note that a single time series may have more than one source - e.g. when we stitch together data from different time periods by different producers or when we calculate per capita metrics using population data from a second source.

Preparing this data involves several processing steps. Depending on the data, this can include standardizing country names and world region definitions, converting units, calculating derived indicators such as per capita measures, as well as adding or adapting metadata such as the name or the description given to an indicator.
[Read about our data pipeline](https://docs.owid.io/projects/etl/).

## Detailed information about the data


### Share of one-year-olds who have had three doses of the diphtheria, tetanus and pertussis vaccine – WHO/UNICEF
Share of one-year-olds who have had three doses of the combined diphtheria, tetanus and pertussis vaccine in a given year.
Last updated: October 5, 2026  
Next expected update: October 2027  
Date range: 1980–2025  
Unit: %  
Source: WHO & UNICEF (2026); UN, World Population Prospects (2024) – processed by Our World in Data  

#### How to cite this data

WHO & UNICEF (2026); UN, World Population Prospects (2024) – processed by Our World in Data

#### What you should know about this data
- This chart shows official estimates of national immunization coverage published by the WHO and UNICEF. The estimates include all WHO member states, even those that did not report 2025 data. For non-reporting countries, WHO uses statistical methods to extrapolate from previously reported data, ensuring global coverage can be assessed.
- Global and regional vaccination coverage are population-weighted averages, calculated using our [definition of regions](https://ourworldindata.org/world-region-map-definitions#our-world-in-data) and population data from the [UN World Population prospects](https://population.un.org/wpp/). In 2025, approximately 5% of countries did not report data, requiring extrapolation from previous years to maintain complete global estimates.
- These estimates combine several sources: official administrative data from health facilities, coverage surveys that meet WHO quality standards, and other relevant information like vaccine supply issues or schedule changes. The accuracy of these estimates depends on how complete and reliable each country’s reporting systems are.


## Sources

These are the sources behind the data in this package. Each time series above names the ones it draws on in its citation.

### WHO & UNICEF – WHO Immunization Data – Vaccination coverage

These estimates are based on quantitative data:

1) Country-reported coverage data (official and administrative coverage)
2) Survey coverage (from survey final reports, and complying with minimum set of quality criteria), and are informed by contextual information (e.g., stock-outs, changes in schedule, and other relevant information where available and appropriate).

As such, these estimates are affected by the availability and quality of the underlying empirical data.

Producer: WHO & UNICEF  
Published: 2026-07-15  
Retrieved on: 2026-10-05  
Retrieved from: https://immunizationdata.who.int/global?topic=Vaccination-coverage&location=  
Direct download: https://srhdpeuwpubsa-geecgzbpd5h0fueu.z01.azurefd.net/whdh/WIISE/export/coverage-data.xlsx  
License: © WHO (https://www.who.int/about/policies/terms-of-use)  

Citation: WHO/UNICEF Estimates of National Immunization Coverage (WUENIC), 2025 Revision (completed 15 July 2026), data from 1980-2025.

### United Nations – World Population Prospects

World Population Prospects 2024 is the 28th edition of the official estimates and projections of the global population that have been published by the United Nations since 1951. The estimates are based on all available sources of data on population size and levels of fertility, mortality and international migration for 237 countries or areas. If you have questions about this dataset, please refer to [their FAQ](https://population.un.org/wpp/faqs). You can also explore [data sources](https://population.un.org/wpp/data-sources) for each country or visit [their main page](https://population.un.org/wpp/) for more details.

Producer: United Nations  
Published: 2024-07-11  
Retrieved on: 2024-07-11  
Retrieved from: https://population.un.org/wpp/downloads/  
Direct download: https://population.un.org/wpp/assets/Excel%20Files/1_Indicator%20(Standard)/CSV_FILES/WPP2024_PopulationBySingleAgeSex_Medium_1950-2023.csv.gz  
License: CC BY 3.0 IGO (https://population.un.org/wpp/downloads/)  

Citation: United Nations, Department of Economic and Social Affairs, Population Division (2024). World Population Prospects 2024, Online Edition.

### United Nations – World Population Prospects – Interim Update

World Population Prospects 2024 is the 28th edition of the official estimates and projections of the global population that have been published by the United Nations since 1951. The estimates are based on all available sources of data on population size and levels of fertility, mortality and international migration for 237 countries or areas. If you have questions about this dataset, please refer to [their FAQ](https://population.un.org/wpp/faqs). You can also explore [data sources](https://population.un.org/wpp/data-sources) for each country or visit [their main page](https://population.un.org/wpp/) for more details.

This is an interim update containing revised medium-variant estimates and projections for Togo.

Producer: United Nations  
Published: 2026-01-19  
Retrieved on: 2026-03-31  
Retrieved from: https://population.un.org/wpp/downloads/  
Direct download: https://population.un.org/wpp/assets/Excel%20Files/1_Indicator%20(Standard)/WPP2024_CSV_files_update.zip  
License: CC BY 3.0 IGO (https://population.un.org/wpp/downloads/)  

Citation: United Nations, Department of Economic and Social Affairs, Population Division (2024). World Population Prospects 2024, Online Edition.

    