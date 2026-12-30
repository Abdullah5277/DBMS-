# DBMS-

# Distributed Banking System Using PostgreSQL

## Project Overview

This project is a simple Distributed Banking System developed using PostgreSQL. It contains three bank branches located in Lahore, Faisalabad, and Karachi. Each branch maintains its own database, while PostgreSQL Foreign Data Wrapper (FDW) is used to connect the databases.

The system supports ATM cash withdrawals, inter-branch money transfers, and a global view of customer accounts.

## Technologies Used

- PostgreSQL
- PL/pgSQL
- PostgreSQL Foreign Data Wrapper (`postgres_fdw`)
- SQL
- Foreign Tables
- Database Views

## System Architecture

The project consists of three branch databases:

| Branch | Database | Foreign Server |
|---|---|---|
| Lahore | Local Database | Not Required |
| Faisalabad | branch_2_db | fsd_server |
| Karachi | branch_3_db | khi_server |

All databases run on `localhost:5432` to simulate a distributed database environment.

## Main Features

- Separate database for each bank branch.
- Customer and account management.
- ATM cash withdrawal functionality.
- Inter-branch money transfers.
- Remote database connectivity using PostgreSQL FDW.
- Transaction records and audit logs.
- Global accounts view using `UNION ALL`.
- Database constraints for data integrity.
- PL/pgSQL functions for banking operations.

## Database Tables

The project includes the following tables:

- `branches`
- `customers`
- `accounts`
- `atms`
- `atm_cash`
- `transactions`
- `audit_logs`

## Main Functions

### 1. withdraw_cash()
Withdraws money from a customer's account and updates the available ATM cash.

### 2. transfer_to_fsd()
Transfers money from the Lahore branch to the Faisalabad branch.

### 3. transfer_to_khi()
Transfers money from the Lahore branch to the Karachi branch.

## Global Accounts View

The `global_accounts` view combines account information from all three branches.

```sql
SELECT *
FROM global_accounts
ORDER BY account_number;
```

## Sample Test Cases

| Operation | Expected Result |
|---|---|
| Withdraw 5,000 from account 100001 | Balance becomes 45,000 |
| Transfer 2,000 to Faisalabad | Sender balance becomes 43,000 |
| Transfer 1,000 to Karachi | Sender balance becomes 29,000 |

*Note: These are expected results calculated for a fresh database.*

## Setup Instructions

1. Install PostgreSQL on your system.
2. Create three databases for Lahore, Faisalabad, and Karachi.
3. Create the required tables in all branch databases.
4. Enable the `postgres_fdw` extension.
5. Configure foreign servers and user mappings.
6. Import remote schemas into the Lahore database.
7. Execute the SQL functions and view definitions.
8. Run the test queries to check the system.

## Project Limitations

- No automatic two-phase commit across all databases.
- Database credentials need better security.
- Failed operations are not retained in the audit log.
- Remote and local transaction records do not share a common reference.

## Future Improvements

- Implement better distributed transaction management.
- Improve database security and user permissions.
- Add a shared transaction reference.
- Add reverse transfers between branches.
- Implement deposit functionality.
- Improve error handling and recovery.

## Learning Outcomes

This project helped us understand:

- Distributed database concepts.
- PostgreSQL FDW connectivity.
- Foreign tables and remote database access.
- PL/pgSQL functions.
- Transaction handling and data integrity.
- Global views in distributed systems.

## Author

**Muhammad Abdullah**



## Conclusion

This project demonstrates how multiple PostgreSQL databases can work together as a distributed banking system. It provides practical experience with remote database connectivity, banking operations, transaction management, and global data access.
