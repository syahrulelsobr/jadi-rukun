CREATE TABLE users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('super_admin', 'admin', 'user')),
  member_id INTEGER REFERENCES members(id),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE members (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  number TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  address TEXT,
  phone TEXT,
  joined_at TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'inactive')),
  inactive_reason TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE sessions (
  token TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at TEXT NOT NULL
);

CREATE TABLE fund_balances (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  balance INTEGER NOT NULL DEFAULT 0 CHECK (balance >= 0),
  opening_balance INTEGER NOT NULL DEFAULT 0 CHECK (opening_balance >= 0)
);

CREATE TABLE dues (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  member_id INTEGER NOT NULL REFERENCES members(id),
  period TEXT NOT NULL,
  amount INTEGER NOT NULL CHECK (amount > 0),
  paid_amount INTEGER NOT NULL DEFAULT 0 CHECK (paid_amount >= 0 AND paid_amount <= amount),
  status TEXT NOT NULL DEFAULT 'unpaid' CHECK (status IN ('unpaid', 'partial', 'paid')),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (member_id, period)
);

CREATE TABLE payments (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  transaction_no TEXT NOT NULL UNIQUE,
  member_id INTEGER NOT NULL REFERENCES members(id),
  amount INTEGER NOT NULL CHECK (amount > 0),
  received_at TEXT NOT NULL,
  method TEXT NOT NULL CHECK (method IN ('cash', 'transfer')),
  note TEXT,
  created_by INTEGER NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE payment_allocations (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  payment_id INTEGER NOT NULL REFERENCES payments(id),
  due_id INTEGER NOT NULL REFERENCES dues(id),
  amount INTEGER NOT NULL CHECK (amount > 0)
);

CREATE TABLE expenses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  operation_id TEXT NOT NULL UNIQUE,
  description TEXT NOT NULL,
  category TEXT NOT NULL,
  total_amount INTEGER NOT NULL CHECK (total_amount > 0),
  spent_at TEXT NOT NULL,
  note TEXT,
  created_by INTEGER NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE expense_allocations (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  expense_id INTEGER NOT NULL REFERENCES expenses(id),
  fund_id INTEGER NOT NULL REFERENCES fund_balances(id),
  amount INTEGER NOT NULL CHECK (amount > 0)
);

CREATE TABLE fund_ledger (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  fund_id INTEGER NOT NULL REFERENCES fund_balances(id),
  direction TEXT NOT NULL CHECK (direction IN ('in', 'out')),
  amount INTEGER NOT NULL CHECK (amount > 0),
  occurred_at TEXT NOT NULL,
  payment_id INTEGER REFERENCES payments(id),
  expense_id INTEGER REFERENCES expenses(id),
  description TEXT NOT NULL,
  created_by INTEGER NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE activities (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  description TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX sessions_expiry_idx ON sessions(expires_at);
CREATE INDEX dues_member_period_idx ON dues(member_id, period);
CREATE INDEX payments_received_at_idx ON payments(received_at);
CREATE INDEX expenses_spent_at_idx ON expenses(spent_at);
CREATE INDEX ledger_fund_date_idx ON fund_ledger(fund_id, occurred_at);

INSERT INTO fund_balances(id, name, balance, opening_balance) VALUES
  (1, 'Dana Sosial', 0, 0),
  (2, 'Dana Halal Bihalal', 0, 0),
  (3, 'Dana Santunan', 0, 0);

CREATE TRIGGER payment_allocation_validate
BEFORE INSERT ON payment_allocations
BEGIN
  SELECT CASE
    WHEN NOT EXISTS (
      SELECT 1 FROM dues
      WHERE id = NEW.due_id AND paid_amount + NEW.amount <= amount
    )
    THEN RAISE(ABORT, 'payment allocation exceeds due')
  END;
END;

CREATE TRIGGER payment_allocation_apply
AFTER INSERT ON payment_allocations
BEGIN
  UPDATE fund_balances
  SET balance = balance + CASE id
    WHEN 1 THEN
      CAST((SELECT (paid_amount + NEW.amount) * 10000 / 25000 FROM dues WHERE id = NEW.due_id) AS INTEGER)
      - CAST((SELECT paid_amount * 10000 / 25000 FROM dues WHERE id = NEW.due_id) AS INTEGER)
    WHEN 2 THEN
      CAST((SELECT (paid_amount + NEW.amount) * 10000 / 25000 FROM dues WHERE id = NEW.due_id) AS INTEGER)
      - CAST((SELECT paid_amount * 10000 / 25000 FROM dues WHERE id = NEW.due_id) AS INTEGER)
    WHEN 3 THEN
      NEW.amount
      - 2 * (
        CAST((SELECT (paid_amount + NEW.amount) * 10000 / 25000 FROM dues WHERE id = NEW.due_id) AS INTEGER)
        - CAST((SELECT paid_amount * 10000 / 25000 FROM dues WHERE id = NEW.due_id) AS INTEGER)
      )
  END
  WHERE id IN (1, 2, 3);

  INSERT INTO fund_ledger(fund_id, direction, amount, occurred_at, payment_id, description, created_by)
  SELECT f.id, 'in',
    CASE f.id
      WHEN 1 THEN
        CAST((d.paid_amount + NEW.amount) * 10000 / 25000 AS INTEGER)
        - CAST(d.paid_amount * 10000 / 25000 AS INTEGER)
      WHEN 2 THEN
        CAST((d.paid_amount + NEW.amount) * 10000 / 25000 AS INTEGER)
        - CAST(d.paid_amount * 10000 / 25000 AS INTEGER)
      WHEN 3 THEN
        NEW.amount - 2 * (
          CAST((d.paid_amount + NEW.amount) * 10000 / 25000 AS INTEGER)
          - CAST(d.paid_amount * 10000 / 25000 AS INTEGER)
        )
    END,
    p.received_at,
    p.id,
    'Pembayaran ' || d.period,
    p.created_by
  FROM fund_balances f
  JOIN dues d ON d.id = NEW.due_id
  JOIN payments p ON p.id = NEW.payment_id
  WHERE f.id IN (1, 2, 3)
    AND CASE f.id
      WHEN 1 THEN
        CAST((d.paid_amount + NEW.amount) * 10000 / 25000 AS INTEGER)
        - CAST(d.paid_amount * 10000 / 25000 AS INTEGER)
      WHEN 2 THEN
        CAST((d.paid_amount + NEW.amount) * 10000 / 25000 AS INTEGER)
        - CAST(d.paid_amount * 10000 / 25000 AS INTEGER)
      WHEN 3 THEN
        NEW.amount - 2 * (
          CAST((d.paid_amount + NEW.amount) * 10000 / 25000 AS INTEGER)
          - CAST(d.paid_amount * 10000 / 25000 AS INTEGER)
        )
    END > 0;

  UPDATE dues
  SET paid_amount = paid_amount + NEW.amount,
      status = CASE
        WHEN paid_amount + NEW.amount >= amount THEN 'paid'
        ELSE 'partial'
      END
  WHERE id = NEW.due_id;
END;

CREATE TRIGGER expense_allocation_apply
AFTER INSERT ON expense_allocations
BEGIN
  UPDATE fund_balances
  SET balance = balance - NEW.amount
  WHERE id = NEW.fund_id;

  INSERT INTO fund_ledger(fund_id, direction, amount, occurred_at, expense_id, description, created_by)
  SELECT f.id, 'out', NEW.amount, e.spent_at, e.id, e.description, e.created_by
  FROM fund_balances f
  JOIN expenses e ON e.id = NEW.expense_id
  WHERE f.id = NEW.fund_id;
END;

CREATE TRIGGER expense_balance_guard
BEFORE UPDATE OF balance ON fund_balances
WHEN NEW.balance < 0
BEGIN
  SELECT RAISE(ABORT, 'fund balance cannot be negative');
END;
