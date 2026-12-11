# RWANDA LIBRARY LINK
## Business Rules

### 1. Introduction

This document defines the six main business rules that govern borrowing, book availability, user activities, and inter-library transfers in Rwanda Library Link.

### 2. Business Rules

**BR01 – Active Account Verification**

Only users with ACTIVE accounts can perform borrowing-related activities. Users with INACTIVE or SUSPENDED accounts cannot search, borrow, or submit borrowing requests.

**BR02 – Concurrent Borrowing Limit**

A reader cannot have more than three active loans or pending borrowing requests simultaneously.

**BR03 – Local Availability Restriction**

An inter-library borrowing request is not allowed when an available copy of the requested book exists at the reader's home library.

**BR04 – Borrowing Duration and Overdue Restrictions**

Approved loans receive a due date based on the applicable branch borrowing policy. The default loan duration is 14 days. Readers with overdue, unreturned books cannot submit new borrowing requests.

**BR05 – Transit Lock Constraint**

Book copies marked IN_TRANSIT cannot be reserved, loaned, or requested again until their arrival at the receiving branch is confirmed.

**BR06 – Inventory Condition Rule**

Book copies marked DAMAGED or LOST cannot be loaned or approved for inter-library transfer.

### 3. Implementation

These rules will be enforced using Oracle SQL constraints, PL/SQL procedures, functions, and triggers where appropriate.

Each rule will be tested using valid and invalid transactions to demonstrate that the system enforces the required restrictions.

### 4. Expected Outcome

The business rules will help maintain accurate inventory records, prevent unauthorized borrowing activities, protect library resources, and ensure fair resource sharing among participating libraries.