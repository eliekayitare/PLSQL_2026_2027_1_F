Assignment 1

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

Step 3: Clone the Repository

Open Git Bash and go to your course folder.

cd path/to/course/folder

Clone the repository:

git clone repository_link
cd repository_name

Create your branch:

git branch StudentID_Firstname_lastname_Assignment1
git checkout StudentID_Firstname_lastname_Assignment1

Check your branch:

git branch

Step 4: Run the SQL Codes

1. Open the SQL files in Oracle SQL Developer.
2. Run the codes and check the results.
3. Fix any errors and run them again.
4. Save the files when everything works correctly.

Step 5: Commit Your Work

In Git Bash:

git add .
git status
git commit -m "Complete Assignment 1"

Check git status to make sure only your assignment files are included.

Step 6: Push to GitHub

git push origin StudentID_Firstname_lastname_Assignment1

Step 7: Final Check

Open GitHub and:

* Select your branch.
* Open the assignment1 folder.
* Confirm your SQL files are there.
* Make sure everything is correct before submitting.
