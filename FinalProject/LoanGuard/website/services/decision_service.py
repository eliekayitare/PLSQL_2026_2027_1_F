
import oracledb

from auth import get_authenticated_connection


def evaluate_loan(loan_id):
    """Execute the existing Oracle LoanGuard decision engine."""

    if not isinstance(loan_id, int) or loan_id <= 0:
        raise ValueError("A valid positive Loan ID is required.")

    connection = get_authenticated_connection()

    if connection is None:
        raise RuntimeError("No authenticated Oracle session.")

    cursor = connection.cursor()

    try:
        decision_status = cursor.var(oracledb.STRING, size=100)
        decision_reason = cursor.var(oracledb.STRING, size=4000)
        risk_band = cursor.var(oracledb.STRING, size=100)

        cursor.callproc(
            "MACOL.LG_DECISION_PKG.MAKE_DECISION",
            [
                loan_id,
                decision_status,
                decision_reason,
                risk_band
            ]
        )

        return {
            "loan_id": loan_id,
            "decision_status": decision_status.getvalue(),
            "decision_reason": decision_reason.getvalue(),
            "risk_band": risk_band.getvalue()
        }

    finally:
        cursor.close()


def get_decision_stats():
    """Retrieve live decision statistics from Oracle."""
    connection = get_authenticated_connection()

    if connection is None:
        raise RuntimeError("No authenticated Oracle session.")

    cursor = connection.cursor()
    result_cursor = None

    try:
        result_variable = cursor.var(oracledb.CURSOR)

        cursor.callproc(
            "MACOL.LG_DECISION_QUERY_PKG.GET_DECISION_STATS",
            [result_variable]
        )

        result_cursor = result_variable.getvalue()
        row = result_cursor.fetchone()

        if row is None:
            return {
                "total_decisions": 0,
                "approved_count": 0,
                "rejected_count": 0,
                "manual_review_count": 0
            }

        return {
            "total_decisions": row[0],
            "approved_count": row[1],
            "rejected_count": row[2],
            "manual_review_count": row[3]
        }

    finally:
        if result_cursor is not None:
            result_cursor.close()
        cursor.close()


def get_decision_history():
    """Retrieve the latest 100 decision records from Oracle."""
    connection = get_authenticated_connection()

    if connection is None:
        raise RuntimeError("No authenticated Oracle session.")

    cursor = connection.cursor()
    result_cursor = None

    try:
        result_variable = cursor.var(oracledb.CURSOR)

        cursor.callproc(
            "MACOL.LG_DECISION_QUERY_PKG.GET_DECISION_HISTORY",
            [result_variable]
        )

        result_cursor = result_variable.getvalue()

        columns = [
            column[0].lower()
            for column in result_cursor.description
        ]

        return [
            dict(zip(columns, row))
            for row in result_cursor.fetchall()
        ]

    finally:
        if result_cursor is not None:
            result_cursor.close()
        cursor.close()

