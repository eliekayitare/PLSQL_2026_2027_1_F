
from services.loan_service import get_loan


def main():
    loan = get_loan(217)

    if loan is None:
        print("Loan 217 was not found.")
        return

    print("LOAN RETRIEVAL SUCCESSFUL")
    print("------------------------")

    for key, value in loan.items():
        print(f"{key}: {value}")


if __name__ == "__main__":
    main()
