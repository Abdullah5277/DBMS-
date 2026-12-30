-- ===== LAHORE BRANCH (BRANCH 1) =====

-- TABLES
CREATE TABLE IF NOT EXISTS branches (
    branch_id INTEGER PRIMARY KEY,
    branch_name VARCHAR(100) NOT NULL,
    city VARCHAR(100) NOT NULL
);

CREATE TABLE IF NOT EXISTS customers (
    customer_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) UNIQUE,
    address TEXT,
    branch_id INTEGER REFERENCES branches(branch_id)
);

CREATE TABLE IF NOT EXISTS accounts (
    account_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    account_number VARCHAR(30) UNIQUE NOT NULL,
    customer_id INTEGER REFERENCES customers(customer_id),
    branch_id INTEGER REFERENCES branches(branch_id),
    balance NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (balance >= 0),
    account_status VARCHAR(20) DEFAULT 'active'
);

CREATE TABLE IF NOT EXISTS atms (
    atm_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    atm_code VARCHAR(30) UNIQUE NOT NULL,
    branch_id INTEGER REFERENCES branches(branch_id),
    atm_location VARCHAR(150)
);

CREATE TABLE IF NOT EXISTS atm_cash (
    atm_id INTEGER PRIMARY KEY REFERENCES atms(atm_id),
    available_cash NUMERIC(12,2) NOT NULL DEFAULT 0
        CHECK (available_cash >= 0)
);

CREATE TABLE IF NOT EXISTS transactions (
    transaction_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    transaction_ref UUID NOT NULL UNIQUE DEFAULT gen_random_uuid(),
    account_id INTEGER REFERENCES accounts(account_id),
    atm_id INTEGER REFERENCES atms(atm_id),
    transaction_type VARCHAR(20) NOT NULL
        CHECK (transaction_type IN ('deposit','withdrawal','transfer')),
    amount NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    transaction_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) DEFAULT 'successful'
);

CREATE TABLE IF NOT EXISTS audit_logs (
    log_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    action VARCHAR(100) NOT NULL,
    description TEXT,
    log_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- SAMPLE DATA
INSERT INTO branches VALUES (1, 'Main Branch', 'Lahore')
ON CONFLICT (branch_id) DO NOTHING;

INSERT INTO customers (customer_name, phone, address, branch_id)
VALUES ('Ali Ahmed', '03001111111', 'Lahore', 1),
       ('Sara Khan', '03002222222', 'Lahore', 1)
ON CONFLICT (phone) DO NOTHING;

INSERT INTO accounts (account_number, customer_id, branch_id, balance)
SELECT '100001', customer_id, 1, 50000
FROM customers WHERE phone = '03001111111'
ON CONFLICT (account_number) DO NOTHING;

INSERT INTO accounts (account_number, customer_id, branch_id, balance)
SELECT '100002', customer_id, 1, 30000
FROM customers WHERE phone = '03002222222'
ON CONFLICT (account_number) DO NOTHING;

INSERT INTO atms (atm_code, branch_id, atm_location)
VALUES ('ATM-LHR-01', 1, 'Lahore Main Branch')
ON CONFLICT (atm_code) DO NOTHING;

INSERT INTO atm_cash (atm_id, available_cash)
SELECT atm_id, 200000 FROM atms WHERE atm_code = 'ATM-LHR-01'
ON CONFLICT (atm_id) DO NOTHING;

-- FDW CONNECTIONS
CREATE EXTENSION IF NOT EXISTS postgres_fdw;

CREATE SERVER IF NOT EXISTS fsd_server FOREIGN DATA WRAPPER postgres_fdw
OPTIONS (host 'localhost', port '5432', dbname 'branch_2_db');

CREATE SERVER IF NOT EXISTS khi_server FOREIGN DATA WRAPPER postgres_fdw
OPTIONS (host 'localhost', port '5432', dbname 'branch_3_db');

CREATE USER MAPPING IF NOT EXISTS FOR postgres SERVER fsd_server
OPTIONS (user 'postgres', password 'Last8digit');

CREATE USER MAPPING IF NOT EXISTS FOR postgres SERVER khi_server
OPTIONS (user 'postgres', password 'Last8digit');

CREATE SCHEMA IF NOT EXISTS fsd_remote;
CREATE SCHEMA IF NOT EXISTS khi_remote;

DROP FOREIGN TABLE IF EXISTS
    fsd_remote.customers, fsd_remote.accounts, fsd_remote.transactions,
    khi_remote.customers, khi_remote.accounts, khi_remote.transactions;

IMPORT FOREIGN SCHEMA public LIMIT TO (customers, accounts, transactions)
FROM SERVER fsd_server INTO fsd_remote;

IMPORT FOREIGN SCHEMA public LIMIT TO (customers, accounts, transactions)
FROM SERVER khi_server INTO khi_remote;

CREATE FOREIGN TABLE IF NOT EXISTS fsd_remote.txn_insert (
    account_id INTEGER,
    transaction_type VARCHAR(20),
    amount NUMERIC(12,2)
) SERVER fsd_server
OPTIONS (schema_name 'public', table_name 'transactions');

-- WITHDRAWAL
CREATE OR REPLACE FUNCTION withdraw_cash(
    p_account VARCHAR, p_atm VARCHAR, p_amount NUMERIC
) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE
    v_account_id INTEGER;
    v_atm_id INTEGER;
    v_ref UUID;
BEGIN
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Amount 0 se zyada honi chahiye';
    END IF;

    UPDATE accounts SET balance = balance - p_amount
    WHERE account_number = p_account
      AND account_status = 'active' AND balance >= p_amount
    RETURNING account_id INTO v_account_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Account invalid/inactive ya balance kam hai';
    END IF;

    UPDATE atm_cash c SET available_cash = c.available_cash - p_amount
    FROM atms a
    WHERE a.atm_id = c.atm_id AND a.atm_code = p_atm
      AND c.available_cash >= p_amount
    RETURNING c.atm_id INTO v_atm_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'ATM invalid hai ya cash kam hai';
    END IF;

    INSERT INTO transactions (account_id, atm_id, transaction_type, amount)
    VALUES (v_account_id, v_atm_id, 'withdrawal', p_amount)
    RETURNING transaction_ref INTO v_ref;

    INSERT INTO audit_logs (action, description)
    VALUES ('withdrawal', p_account || ' se ' || p_amount);

    RETURN v_ref;
END $$;

-- TRANSFER: LAHORE -> FAISALABAD
CREATE OR REPLACE FUNCTION transfer_to_fsd(
    p_from VARCHAR, p_to VARCHAR, p_amount NUMERIC
) RETURNS TEXT LANGUAGE plpgsql AS $$
DECLARE
    v_from INTEGER;
    v_to INTEGER;
BEGIN
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Amount 0 se zyada honi chahiye';
    END IF;

    UPDATE accounts SET balance = balance - p_amount
    WHERE account_number = p_from
      AND account_status = 'active' AND balance >= p_amount
    RETURNING account_id INTO v_from;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Sender invalid ya balance kam hai';
    END IF;

    UPDATE fsd_remote.accounts SET balance = balance + p_amount
    WHERE account_number = p_to AND account_status = 'active'
    RETURNING account_id INTO v_to;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Receiver account nahi mila';
    END IF;

    INSERT INTO transactions (account_id, transaction_type, amount)
    VALUES (v_from, 'transfer', p_amount);
    INSERT INTO fsd_remote.txn_insert VALUES (v_to, 'deposit', p_amount);
    INSERT INTO audit_logs (action, description)
    VALUES ('transfer', p_from || ' -> ' || p_to || ': ' || p_amount);

    RETURN 'Transfer successful';
END $$;


SELECT withdraw_cash('100001', 'ATM-LHR-01', 5000);
SELECT transfer_to_fsd('100001', '200001', 2000);
SELECT * FROM accounts;
SELECT * FROM fsd_remote.accounts;



CREATE FOREIGN TABLE IF NOT EXISTS khi_remote.txn_insert (
    account_id INTEGER,
    transaction_type VARCHAR(20),
    amount NUMERIC(12,2)
) SERVER khi_server
OPTIONS (schema_name 'public', table_name 'transactions');

CREATE OR REPLACE FUNCTION transfer_to_khi(
    p_from VARCHAR, p_to VARCHAR, p_amount NUMERIC
) RETURNS TEXT LANGUAGE plpgsql AS $$
DECLARE
    v_from INTEGER;
    v_to INTEGER;
BEGIN
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Amount 0 se zyada honi chahiye';
    END IF;

    UPDATE accounts SET balance = balance - p_amount
    WHERE account_number = p_from
      AND account_status = 'active' AND balance >= p_amount
    RETURNING account_id INTO v_from;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Sender invalid ya balance kam hai';
    END IF;

    UPDATE khi_remote.accounts SET balance = balance + p_amount
    WHERE account_number = p_to AND account_status = 'active'
    RETURNING account_id INTO v_to;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Receiver account nahi mila';
    END IF;

    INSERT INTO transactions (account_id, transaction_type, amount)
    VALUES (v_from, 'transfer', p_amount);
    INSERT INTO khi_remote.txn_insert VALUES (v_to, 'deposit', p_amount);
    INSERT INTO audit_logs (action, description)
    VALUES ('transfer', p_from || ' -> ' || p_to || ': ' || p_amount);

    RETURN 'Transfer successful';
END $$;


SELECT transfer_to_khi('100002', '300001', 1000);
SELECT * FROM khi_remote.accounts ORDER BY account_number;



CREATE OR REPLACE VIEW global_accounts AS
SELECT account_number, balance, branch_id, 'Lahore' AS site FROM accounts
UNION ALL
SELECT account_number, balance, branch_id, 'Faisalabad' FROM fsd_remote.accounts
UNION ALL
SELECT account_number, balance, branch_id, 'Karachi' FROM khi_remote.accounts;

SELECT * FROM global_accounts ORDER BY account_number;


