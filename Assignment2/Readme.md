# PLSQL Assignment 2 Readme Report.
Sharangabo Marvin Joseph  
ID: 29729  
Branch: 29729_marvin_sharangabo_assignment2.
## Introduction.
This readme file is going to explain the process of how the assignment was done. The assignment was to create a clone of the class repository 'eliekayitare/PLSQL_2026_2027_1_F' to a local workspace.

From the default branch, I created a branch 29729_marvin_sharangabo_assignment2. Inside this branch, I created Assignment2 directory to store all required files: The main sql file 29729_marvin_sharangabo_assignment2.sql'. The PDF report (29729_marvin_sharangabo_assignment2.pdf). The documentation README.md.

### Section A.

### Section B.
For task B1, we declared and initialized some variables which included a boolean variable that we converted to a text using IF/ELSE in order to give it as an output. Discovered that Boolean variables need to be converted into text before giving them as output.

For task B2, we declared variable using %TYPE to make sure that they can hold the variable that will be selected into them. Uisng %TYPE ensures that your variable meets all requirement to hold the data from that particular column.

For task B3, we declared a variable v_emp using %ROWTYPE in order for it to hold all the columns  data types for a single row. We then using EXTRACT() to get the year out of the whole date then we using TRUNC to know exactly hoe many full years she had worked (this removed the decimals or remaining months).  