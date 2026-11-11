/*
 * hw1.c
 *
 * description: Loan amortization calculator. Reads a loan principal,
 * an annual interest rate and a fixed monthly payment, then prints a month-by-month schedule showing how each 
 * payment is split between interest and principal until the balance reaches $0.00.
 *
 * author: Corban <rwigambacorban@gmail.com>
 */
#include <stdio.h>
 
#define PERCENT_DIVISOR 100.0f
#define MONTHS_PER_YEAR 12.0f
 
int main(void)
{

    float principal;    
    float annual_rate;  
    float payment;      
 
    printf("=== Loan Amortization Calculator ===\n");
 
    printf("Enter principal amount ($): ");
    if (scanf("%f", &principal) != 1) {
        printf("\nError: invalid principal amount\n");
        return 1;
    }
 
    printf("Enter annual interest rate (%%): ");
    if (scanf("%f", &annual_rate) != 1) {
        printf("\nError: invalid annual interest rate\n");
        return 1;
    }
 
    printf("Enter monthly payment ($): ");
    if (scanf("%f", &payment) != 1) {
        printf("\nError: invalid monthly payment\n");
        return 1;
    }
 
    
    float monthly_rate = annual_rate / PERCENT_DIVISOR / MONTHS_PER_YEAR;
    float first_interest = principal * monthly_rate;
    if (payment <= first_interest) {
        printf("\n\nError: Monthly payment of %.2f is too low!\n", payment);
        printf("Minimum monthly payment must be greater than %.2f to cover interest\n",
               first_interest);n
        return 0;
    }

    float balance = principal;
    int month = 1;
 
    while (balance > 0.0f) {
        float interest = balance * monthly_rate;   
        float principal_part = payment - interest; 
        float this_payment = payment;
 
        if (principal_part >= balance) {
    
            principal_part = balance;
            this_payment = balance + interest;
            balance = 0.0f;
        } else {
            balance -= principal_part;
        }
 
        printf("Month -> %d; Payment -> $%.2f; Interest -> $%.2f; "
               "Principal -> $%.2f; Balance -> $%.2f\n",
               month, this_payment, interest, principal_part, balance);
        month++;
    }
 
    return 0;
}
 