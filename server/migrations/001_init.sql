-- Money is stored in paise. Milk quantity is counted in 500 ml units; its price is per litre.
CREATE TABLE vendors (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  phone text UNIQUE,
  name text,
  code text UNIQUE,
  address text,
  lat double precision,
  lng double precision,
  radius_km numeric(5,1) NOT NULL DEFAULT 3,
  window_from time NOT NULL DEFAULT '09:00',
  window_to time NOT NULL DEFAULT '12:00',
  cutoff time NOT NULL DEFAULT '08:30',
  immediate_on boolean NOT NULL DEFAULT true,
  immediate_fee integer NOT NULL DEFAULT 2000 CHECK (immediate_fee >= 0),
  upi_id text,
  total_jars integer CHECK (total_jars >= 0), -- all jars the shop owns; null until the vendor fills it in
  paused boolean NOT NULL DEFAULT false,
  deleted_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE products (
  vendor_id bigint NOT NULL REFERENCES vendors,
  kind text NOT NULL CHECK (kind IN ('jar_plain', 'jar_tap', 'milk')),
  price integer NOT NULL CHECK (price > 0 AND price % 100 = 0),
  active boolean NOT NULL DEFAULT true,
  PRIMARY KEY (vendor_id, kind)
);

-- The price that was valid from each date, so marking an old day late still uses that day's price.
CREATE TABLE price_history (
  vendor_id bigint NOT NULL REFERENCES vendors,
  kind text NOT NULL,
  from_date date NOT NULL,
  price integer NOT NULL,
  PRIMARY KEY (vendor_id, kind, from_date)
);

CREATE TABLE customers (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  phone text UNIQUE, -- null: added by a vendor because they have no phone, or deleted
  name text,
  address text,
  lat double precision,
  lng double precision,
  deleted_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- One customer has a separate account with every vendor.
CREATE TABLE accounts (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  vendor_id bigint NOT NULL REFERENCES vendors,
  customer_id bigint NOT NULL REFERENCES customers,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'stopped')),
  managed_by_vendor boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (vendor_id, customer_id)
);
CREATE INDEX ON accounts (customer_id);

CREATE TABLE plans (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  account_id bigint NOT NULL REFERENCES accounts,
  kind text NOT NULL CHECK (kind IN ('jar_plain', 'jar_tap', 'milk')),
  qty integer NOT NULL CHECK (qty BETWEEN 1 AND 200),
  freq text NOT NULL CHECK (freq IN ('daily', 'alternate', 'weekdays')),
  weekdays integer NOT NULL DEFAULT 0 CHECK (weekdays BETWEEN 0 AND 127), -- bit 0 = Monday
  start_date date NOT NULL,
  end_date date -- last day, inclusive
);
CREATE INDEX ON plans (account_id);

CREATE TABLE skips (
  account_id bigint NOT NULL REFERENCES accounts,
  date date NOT NULL,
  PRIMARY KEY (account_id, date)
);

CREATE TABLE holidays (
  vendor_id bigint NOT NULL REFERENCES vendors,
  date date NOT NULL,
  PRIMARY KEY (vendor_id, date)
);

CREATE TABLE orders (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  account_id bigint NOT NULL REFERENCES accounts,
  key uuid NOT NULL,
  date date NOT NULL,
  immediate boolean NOT NULL,
  due_by timestamptz,
  fee integer NOT NULL DEFAULT 0,
  items jsonb NOT NULL, -- [{kind, qty, price}]
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'delivered', 'missed', 'cancelled')),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (account_id, key)
);

-- One row per product given on a day. The price is copied here, so a later price change never alters old hisab.
CREATE TABLE deliveries (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  account_id bigint NOT NULL REFERENCES accounts,
  order_id bigint REFERENCES orders,
  date date NOT NULL,
  kind text NOT NULL CHECK (kind IN ('jar_plain', 'jar_tap', 'milk', 'fee')),
  qty integer NOT NULL CHECK (qty > 0),
  price integer NOT NULL,
  amount integer NOT NULL, -- 0 when missed
  status text NOT NULL CHECK (status IN ('delivered', 'missed')),
  marked_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE NULLS NOT DISTINCT (account_id, order_id, date, kind)
);

CREATE TABLE empties (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  account_id bigint NOT NULL REFERENCES accounts,
  order_id bigint REFERENCES orders,
  date date NOT NULL,
  qty integer NOT NULL CHECK (qty >= 0),
  UNIQUE NULLS NOT DISTINCT (account_id, order_id, date)
);

CREATE TABLE payments (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  account_id bigint NOT NULL REFERENCES accounts,
  key uuid NOT NULL,
  amount integer NOT NULL CHECK (amount > 0),
  method text NOT NULL CHECK (method IN ('cash', 'upi')),
  status text NOT NULL CHECK (status IN ('claimed', 'confirmed', 'rejected')),
  date date NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (account_id, key)
);

CREATE TABLE otps (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  phone text NOT NULL,
  role text NOT NULL,
  code_hash text NOT NULL,
  expires_at timestamptz NOT NULL,
  tries integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON otps (phone, role, created_at);

CREATE TABLE sessions (
  token_hash text PRIMARY KEY,
  role text NOT NULL CHECK (role IN ('vendor', 'customer')),
  user_id bigint NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL
);
CREATE INDEX ON sessions (role, user_id);
