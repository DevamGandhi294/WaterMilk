-- Empty jars taken back without a delivery. One total per customer and day, so a wrong count can be put right.
CREATE TABLE jar_returns (
  account_id bigint NOT NULL REFERENCES accounts,
  date date NOT NULL,
  qty integer NOT NULL CHECK (qty > 0),
  PRIMARY KEY (account_id, date)
);
