ALTER TABLE customers ADD COLUMN pincode text CHECK (pincode ~ '^[1-9][0-9]{5}$');
