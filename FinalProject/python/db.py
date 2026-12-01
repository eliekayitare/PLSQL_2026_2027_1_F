# the connection to the database, used by all the python files
import oracledb

def connect():
    # thin mode, no oracle client is needed
    return oracledb.connect(user="vaxgap", password="VaxGap2026", dsn="localhost:1521/XEPDB1")


def connect_ai():
    # the read-only user of the chatbot: it can only select from six views of vaxgap
    return oracledb.connect(user="ai_reader", password="AiReader2026", dsn="localhost:1521/XEPDB1")
