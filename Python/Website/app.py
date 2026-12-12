from flask import Flask, request, redirect, render_template_string
import oracledb
import getpass
from datetime import datetime

app = Flask(__name__)

print("Enter your Oracle password:")
password = getpass.getpass()

def connect_db():
    return oracledb.connect(
        user="HECCMS",
        password=password,
        dsn="localhost:1521/XEPDB1"
    )

HTML = """
<!DOCTYPE html>
<html>
<head>
<title>HECCMS</title>
<style>
body {font-family: Arial; background:#f1f5f9; margin:35px;}
h1 {color:#12345a;}
.card {background:white; padding:20px; margin:15px 0;
       border-radius:10px; box-shadow:0 2px 8px #ccc;}
input {padding:10px; margin:6px; width:200px;}
button {background:#12345a; color:white; padding:12px 25px;
        border:0; cursor:pointer; border-radius:5px;}
.success {color:green; font-weight:bold;}
.error {color:red; font-weight:bold;}
</style>
</head>
<body>

<h1>HECCMS - Household Electricity Consumption Monitoring</h1>
<p>Electricity Consumption and Cost Monitoring System</p>

{% if message %}
<p class="{{ status }}">{{ message }}</p>
{% endif %}

<div class="card">
<h2>System Overview</h2>
{% for name, count in counts.items() %}
<p><b>{{ name }}:</b> {{ count }}</p>
{% endfor %}
</div>

<div class="card">
<h2>Enter Electricity Reading</h2>
<form method="POST">
<input name="meter_id" type="number" placeholder="Meter ID" value="1" required>
<input name="reading_date" type="date" value="{{ today }}" required>
<input name="reading_time" type="time" value="{{ current_time }}" required>
<br>
<input name="active_power" type="number" step="0.0001"
placeholder="Active Power (kW)" required>
<input name="reactive_power" type="number" step="0.0001"
placeholder="Reactive Power">
<br>
<input name="voltage" type="number" step="0.001" placeholder="Voltage">
<input name="intensity" type="number" step="0.001" placeholder="Intensity">
<br>
<input name="sub1" type="number" step="0.001" placeholder="Sub-metering 1">
<input name="sub2" type="number" step="0.001" placeholder="Sub-metering 2">
<input name="sub3" type="number" step="0.001" placeholder="Sub-metering 3">
<br><br>
<button type="submit">Save Electricity Reading</button>
</form>
</div>

</body>
</html>
"""

@app.route("/", methods=["GET", "POST"])
def home():
    message = ""
    status = "success"

    if request.method == "POST":
        try:
            conn = connect_db()
            cur = conn.cursor()

            cur.execute("""
                INSERT INTO ELECTRICITY_READINGS
                (METER_ID, READING_DATE, READING_TIME,
                 GLOBAL_ACTIVE_POWER, GLOBAL_REACTIVE_POWER,
                 VOLTAGE, GLOBAL_INTENSITY,
                 SUB_METERING_1, SUB_METERING_2, SUB_METERING_3)
                VALUES
                (:1, :2, :3, :4, :5, :6, :7, :8, :9, :10)
            """, (
                int(request.form["meter_id"]),
                datetime.strptime(request.form["reading_date"], "%Y-%m-%d"),
                request.form["reading_time"],
                float(request.form["active_power"]),
                float(request.form["reactive_power"]) if request.form["reactive_power"] else None,
                float(request.form["voltage"]) if request.form["voltage"] else None,
                float(request.form["intensity"]) if request.form["intensity"] else None,
                float(request.form["sub1"]) if request.form["sub1"] else None,
                float(request.form["sub2"]) if request.form["sub2"] else None,
                float(request.form["sub3"]) if request.form["sub3"] else None
            ))

            conn.commit()
            cur.close()
            conn.close()
            message = "Electricity reading successfully saved to Oracle!"

        except Exception as e:
            message = "Error: " + str(e)
            status = "error"

    counts = {}
    try:
        conn = connect_db()
        cur = conn.cursor()

        tables = [
            "HOUSEHOLDS", "USERS", "METERS",
            "ELECTRICITY_READINGS", "TARIFFS",
            "ELECTRICITY_BILLS", "CONSUMPTION_ALERTS",
            "CONSUMPTION_PREDICTIONS", "AUDIT_LOG"
        ]

        for table in tables:
            cur.execute(f"SELECT COUNT(*) FROM {table}")
            counts[table.replace("_", " ").title()] = cur.fetchone()[0]

        cur.close()
        conn.close()

    except Exception as e:
        message = "Database error: " + str(e)
        status = "error"

    return render_template_string(
        HTML,
        counts=counts,
        message=message,
        status=status,
        today=datetime.now().strftime("%Y-%m-%d"),
        current_time=datetime.now().strftime("%H:%M")
    )

if __name__ == "__main__":
    print("Starting HECCMS Website...")
    app.run(debug=False)