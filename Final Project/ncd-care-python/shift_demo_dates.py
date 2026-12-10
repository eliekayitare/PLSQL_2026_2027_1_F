"""Moves the dates of the demo patients forward so that the newest demo screening is today.
Everything is shifted by the same number of days, so the gaps (and the 30-day follow-up rule) stay the same.
  python shift_demo_dates.py"""
from datetime import date
from db import connect

SUB = "select patient_id from patients where full_name like 'Demo Patient%'"


def main():
    conn = connect()
    cur = conn.cursor()
    cur.execute(f"select max(trunc(screening_date)) from screenings where patient_id in ({SUB})")
    newest = cur.fetchone()[0]
    if newest is None:
        print("no demo screenings found")
        return
    cur.execute("select trunc(sysdate) from dual")
    today = cur.fetchone()[0].date()          # the database's own date (its clock may differ from this computer)
    delta = (today - newest.date()).days
    print(f"newest demo screening: {newest:%d %b %Y}, database date today: {today:%d %b %Y}, shift: {delta} day(s)")
    if delta == 0:
        print("nothing to shift")
        return
    try:
        cur.execute(f"update screenings set screening_date = screening_date + :d where patient_id in ({SUB})", d=delta)
        print("screenings shifted:", cur.rowcount)
        cur.execute(f"""update risk_assessments set assessed_at = assessed_at + numtodsinterval(:d, 'day')
                         where screening_id in (select screening_id from screenings where patient_id in ({SUB}))""", d=delta)
        print("risk assessments shifted:", cur.rowcount)
        cur.execute(f"""update follow_ups set scheduled_date = scheduled_date + :d,
                               completed_date = completed_date + :d where patient_id in ({SUB})""", d=delta)
        print("follow-ups shifted:", cur.rowcount)
        cur.execute(f"update alerts set created_at = created_at + numtodsinterval(:d, 'day') where patient_id in ({SUB})", d=delta)
        print("alerts shifted:", cur.rowcount)
        conn.commit()
        print("done: the newest demo screening is now today")
    except Exception as e:
        conn.rollback()
        print("nothing was changed. Error:", str(e).split("\n")[0])
    conn.close()


if __name__ == "__main__":
    main()
