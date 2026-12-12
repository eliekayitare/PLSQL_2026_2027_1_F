
import oracledb

from auth import get_authenticated_connection


def search_loans(loan_id=None):
    """
    Retrieve loan records through the authorized Oracle query package.
    """

    connection = get_authenticated_connection()

    if connection is None:
        raise RuntimeError("No authenticated Oracle session.")

    cursor = connection.cursor()
    result_cursor = None

    try:
        result_variable = cursor.var(oracledb.CURSOR)

        cursor.callproc(
            "MACOL.LG_LOAN_QUERY_PKG.SEARCH_LOANS",
            [loan_id, result_variable]
        )

        result_cursor = result_variable.getvalue()

        columns = [
            column[0].upper()
            for column in result_cursor.description
        ]

        records = [
            dict(zip(columns, row))
            for row in result_cursor.fetchall()
        ]

        return records

    finally:
        if result_cursor is not None:
            result_cursor.close()

        cursor.close()


def get_loan(loan_id):
    """Retrieve one loan by its ID."""

    if not isinstance(loan_id, int) or loan_id <= 0:
        raise ValueError("A valid positive loan ID is required.")

    records = search_loans(loan_id)

    return records[0] if records else None
