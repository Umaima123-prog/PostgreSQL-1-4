\set threshold 25

\qecho === Task 1: stock below threshold ===
SELECT w.name AS warehouse, p.sku, i.on_hand, i.reserved, i.available
FROM inventory i
JOIN warehouses w ON w.id = i.warehouse_id
JOIN products p ON p.id = i.product_id
WHERE i.available < :threshold
ORDER BY w.name, i.available, p.sku;

\qecho === Task 2: warehouse summary ===
SELECT w.name AS warehouse,
       COALESCE(SUM(i.on_hand), 0)   AS total_on_hand,
       COALESCE(SUM(i.reserved), 0)  AS total_reserved,
       COALESCE(SUM(i.available), 0) AS total_available
FROM warehouses w
LEFT JOIN inventory i ON i.warehouse_id = w.id
GROUP BY w.id, w.name
ORDER BY w.name;

\qecho === Task 3: three lowest-stock products per warehouse ===
SELECT warehouse, sku, available, rn
FROM (
  SELECT w.name AS warehouse, p.sku, i.available,
         ROW_NUMBER() OVER (PARTITION BY w.id ORDER BY i.available, p.sku) AS rn
  FROM inventory i
  JOIN warehouses w ON w.id = i.warehouse_id
  JOIN products p ON p.id = i.product_id
) ranked
WHERE rn <= 3
ORDER BY warehouse, rn;

\qecho === Task 4: stocked in Lahore but not Karachi ===
WITH lahore AS (
  SELECT i.product_id
  FROM inventory i JOIN warehouses w ON w.id = i.warehouse_id
  WHERE w.name = 'Lahore Main' AND i.on_hand > 0
),
karachi AS (
  SELECT i.product_id
  FROM inventory i JOIN warehouses w ON w.id = i.warehouse_id
  WHERE w.name = 'Karachi Hub' AND i.on_hand > 0
)
SELECT p.sku, p.name
FROM products p
WHERE p.id IN (SELECT product_id FROM lahore)
  AND p.id NOT IN (SELECT product_id FROM karachi);