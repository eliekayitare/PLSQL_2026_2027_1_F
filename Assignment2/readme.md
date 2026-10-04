Assignment 2

This README explains how to set up Oracle, run the SQL codes, and submit the assignment through GitHub.

Step 1: Requirements

Make sure you have:

* Oracle Database
* Oracle SQL Developer
* Git Bash
* GitHub account

Step 2: Connect to Oracle

1. Open Oracle SQL Developer.
2. Create or select a database connection.
3. Enter your username, password, host, port, and service name.
4. Click Test, then Connect.
5. If it fails, check that Oracle is running and the connection details are correct.

Step 3: Use the Existing Repository and Add the Assignment 2 Branch
I already had the repository cloned from Assignment 1, so I did not clone it again.
I opened Git Bash and went to the existing repository folder.
cd path/to/repository_name
Before creating the new branch, I checked which branch I was on and that
my working tree was clean:
git status
git branch
I then switched to main, so the new branch would start from the main branch,
and pulled the latest changes:
git checkout main
git pull origin main
Next I created a new branch for Assignment 2 and switched to it:
git branch 2021sen254_corban_rwigamba_assignment2
git checkout 2021sen254_corban_rwigamba_assignment2
Check my branch:
git branch
The new branch 2021sen254_corban_rwigamba_assignment2 is marked with * ,
and my Assignment 1 branch is still in the repository, unchanged.

Step 4: Run the SQL Codes

1. Open the SQL files in Oracle SQL Developer.
2. Run the codes and check the results.
3. Fix any errors and run them again.
4. Save the files when everything works correctly.

Step 5: Commit Your Work

In Git Bash:

git add .
git status
git commit -m "Complete Assignment 2"

Check git status to make sure only your assignment files are included.

Step 6: Push to GitHub

git push origin 20251SEN254_RWIGAMBA_IRAKOZE_CORBAN_Assignment2

Step 7: Final Check

Open GitHub and:

* Select your branch.
* Open the assignment2 folder.
* Confirm your SQL files are there.
* Make sure everything is correct before submitting.
