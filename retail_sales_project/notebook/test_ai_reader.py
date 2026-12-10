# test_ai_reader.py
# proves that the ai_reader user can only read the five ai views
# and cannot read the tables or change any data.
# the password is typed when you run it, so it is never saved in a file.

import getpass
import oracledb

password = getpass.getpass("password for ai_reader (you will not see it as you type): ")

connection = oracledb.connect(
    user="ai_reader",
    password=password,
    dsn="localhost:1521/XEPDB1",
)
cursor = connection.cursor()


def try_sql(label, sql):
    try:
        cursor.execute(sql)
        rows = cursor.fetchall() if cursor.description else []
        print("ALLOWED:", label, rows)
    except oracledb.DatabaseError as error:
        print("BLOCKED:", label, "->", str(error).splitlines()[0])


try_sql("read a view (v_ai_monthly_sales)", "select count(*) from retail_proj.v_ai_monthly_sales")
try_sql("read the sales_lines table", "select count(*) from retail_proj.sales_lines")
try_sql("read the app_users table", "select count(*) from retail_proj.app_users")
try_sql("change data through a view", "update retail_proj.v_ai_alerts set status = 'closed'")
try_sql("delete from the alerts table", "delete from retail_proj.alerts")

connection.rollback()   # nothing is ever kept
connection.close()