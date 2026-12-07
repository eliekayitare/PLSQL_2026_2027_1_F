# test_connection.py
# checks that python can talk to the oracle database.
# the password is typed when you run it, so it is never saved in a file.

import getpass
import oracledb

password = getpass.getpass("password for retail_proj (you will not see it as you type): ")

connection = oracledb.connect(
    user="retail_proj",
    password=password,
    dsn="localhost:1521/XEPDB1",
)

cursor = connection.cursor()
cursor.execute("select count(*) from sales_lines")
print("connected. sales lines in the database:", cursor.fetchone()[0])

connection.close()