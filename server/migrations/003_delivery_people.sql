-- People who deliver for a vendor. They see the day's deliveries only, never money.
CREATE TABLE delivery_people (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  vendor_id bigint NOT NULL REFERENCES vendors,
  name text NOT NULL,
  phone text UNIQUE, -- null once removed, so the number can be added again
  removed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON delivery_people (vendor_id);

ALTER TABLE accounts ADD COLUMN person_id bigint REFERENCES delivery_people; -- who delivers here; null means anyone
ALTER TABLE deliveries ADD COLUMN marked_by bigint REFERENCES delivery_people; -- null means the vendor
ALTER TABLE sessions DROP CONSTRAINT sessions_role_check;
ALTER TABLE sessions ADD CHECK (role IN ('vendor', 'customer', 'delivery'));
