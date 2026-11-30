# PostgreSQL Warehouse Training (Exercises 1-4)

SQL files and notes for the `warehouse_training` database: products, warehouses, inventory, reports, and transactions.

Environment: Windows, PostgreSQL 18.7, `psql`, port 5433.

Connect command:

`psql -U postgres -h localhost -p 5433 -d warehouse_training`

## Files

- `migrations/001_create_warehouses.sql`: creates the `warehouses` table
- `migrations/002_create_inventory.sql`: creates the `inventory` table
- `reports.sql`: the Exercise 3 reports
- `reports_output.txt`: sample output of `reports.sql` on the seed data

## Setup (from zero)

Create the database, then create the tables and seed data in this order:

```sql
CREATE DATABASE warehouse_training;
\c warehouse_training

CREATE TABLE products (
  id          integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  sku         text NOT NULL UNIQUE,
  name        text NOT NULL,
  unit_price  numeric(10,2) NOT NULL CHECK (unit_price >= 0),
  created_at  timestamptz NOT NULL DEFAULT now()
);

INSERT INTO products (sku, name, unit_price) VALUES
 ('SKU-001', 'Pallet Jack', 450.00),
 ('SKU-002', 'Barcode Scanner', 120.50),
 ('SKU-003', 'Shelf Bracket', 15.99),
 ('SKU-004', 'Packing Tape', 3.25),
 ('SKU-005', 'Forklift Battery', 980.00),
 ('SKU-006', 'Safety Vest', 12.75),
 ('SKU-007', 'Label Printer', 210.00),
 ('SKU-008', 'Cardboard Box', 1.10);

\i migrations/001_create_warehouses.sql
\i migrations/002_create_inventory.sql

INSERT INTO warehouses (name, location) VALUES
 ('Lahore Main', 'Lahore'),
 ('Karachi Hub', 'Karachi'),
 ('Islamabad Depot', 'Islamabad');

INSERT INTO inventory (warehouse_id, product_id, on_hand, reserved)
SELECT w.id, p.id, v.on_hand, v.reserved
FROM (VALUES
  ('Lahore Main', 'SKU-001', 50, 10),
  ('Lahore Main', 'SKU-002', 30, 5),
  ('Lahore Main', 'SKU-003', 0, 0),
  ('Lahore Main', 'SKU-004', 200, 40),
  ('Karachi Hub', 'SKU-001', 20, 20),
  ('Karachi Hub', 'SKU-002', 15, 0),
  ('Karachi Hub', 'SKU-005', 8, 2)
) AS v(wh, sku, on_hand, reserved)
JOIN warehouses w ON w.name = v.wh
JOIN products p ON p.sku = v.sku;
```

Run the `\i` lines from the folder that contains `migrations/`. In Exercise 1, SKU-004 was later updated to 5.00 and SKU-008 was deleted.

## Exercise 1: Basics

- `products` uses `numeric(10,2)` for price (exact decimals, no float rounding), `timestamptz` for the creation time, a generated identity `id`, and a `UNIQUE` SKU.
- "Three most expensive in a stable order" is `ORDER BY unit_price DESC, id ASC LIMIT 3`. The `id` breaks ties, so the order never changes.
- `UPDATE ... RETURNING *` and `DELETE ... RETURNING *` show the affected rows.

Constraint errors:

| Test | Rejected by |
|---|---|
| Duplicate SKU | `UNIQUE` constraint `products_sku_key` |
| Missing name | `NOT NULL` constraint on `name` |
| Negative price | `CHECK` constraint `products_unit_price_check` |

## Exercise 2: Warehouses and inventory

- `inventory` belongs to a warehouse and a product through two foreign keys.
- The primary key `(warehouse_id, product_id)` prevents duplicate pairs.
- `on_hand >= 0` and `reserved >= 0` are `CHECK` constraints, and `reserved_within_on_hand` enforces `reserved <= on_hand`.
- `available` is a generated column: `on_hand - reserved`.
- Seed data: two warehouses with overlapping products (SKU-001, SKU-002), one zero-stock item (SKU-003 in Lahore Main), and products with no inventory row (SKU-006, SKU-007).
- `LEFT JOIN ... WHERE i.product_id IS NULL` lists products with no inventory anywhere.

Constraint errors:

| Test | Rejected by |
|---|---|
| Invalid warehouse | `FOREIGN KEY` `inventory_warehouse_id_fkey` |
| Duplicate inventory row | `PRIMARY KEY` `inventory_pkey` |
| reserved > on_hand | `CHECK` `reserved_within_on_hand` |

## Exercise 3: Reports (`reports.sql`)

1. Stock below a threshold (`\set threshold 25`), ordered by warehouse, then available stock, then SKU.
2. Warehouse summary with `LEFT JOIN` and `COALESCE`, so an empty warehouse shows zero totals instead of disappearing.
3. Three lowest-stock products per warehouse with `ROW_NUMBER() OVER (PARTITION BY ...)`.
4. A CTE that lists products stocked in Lahore Main but not in Karachi Hub.

Decisions:

- **Ties (task 3):** ties in available stock are broken by SKU ascending. `ROW_NUMBER()` never repeats a number, so each warehouse returns at most three rows.
- **"Stocked" (task 4):** a product counts as stocked in a warehouse only if `on_hand > 0`. An existing row with zero stock does not count as stocked.

## Exercise 4: Transactions and locking

- `BEGIN` then `UPDATE` then `ROLLBACK`: neither change remained afterwards. A separate valid update was committed with `COMMIT`.
- Session A locked one row with `SELECT ... FOR UPDATE OF i` and left the transaction open.
- Session B ran an `UPDATE` on the same row with `SET lock_timeout`. It waited while A held the lock, and continued right after A ran `COMMIT` or `ROLLBACK`. With A still holding the lock, B failed with `canceling statement due to lock timeout`.

Why reading availability and then updating it separately can oversell: two sessions can both read `available = 1` before either one writes, both decide the sale is allowed, and both write. The second write overwrites the first, so two customers are promised one unit and no error is raised.

Fix: make the check and the update one atomic statement.

```sql
UPDATE inventory SET reserved = reserved + 1
WHERE warehouse_id = 1 AND product_id = 1
  AND on_hand - reserved >= 1;
```

If it reports `UPDATE 0`, there was not enough stock. Locking the row with `SELECT ... FOR UPDATE` inside a transaction also works, because the second session waits and then sees the updated value.