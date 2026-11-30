CREATE TABLE inventory (
  warehouse_id  integer NOT NULL REFERENCES warehouses(id),
  product_id    integer NOT NULL REFERENCES products(id),
  on_hand       integer NOT NULL DEFAULT 0 CHECK (on_hand >= 0),
  reserved      integer NOT NULL DEFAULT 0 CHECK (reserved >= 0),
  available     integer GENERATED ALWAYS AS (on_hand - reserved) STORED,
  PRIMARY KEY (warehouse_id, product_id),
  CONSTRAINT reserved_within_on_hand CHECK (reserved <= on_hand)
);