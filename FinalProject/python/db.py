# the connection to the database, used by all the python files
import oracledb

def connect():
    # thin mode, no oracle client is needed
    return oracledb.connect(user="vaxgap", password="VaxGap2026", dsn="localhost:1521/XEPDB1")
