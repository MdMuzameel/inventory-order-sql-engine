# inventory-order-sql-engine
Relational SQL database engine implementing transactional stock reservation, row-level locking, tiered volume discounts, audit logging, and revenue analytics.
# Inventory & Order Management SQL Engine

A relational database implementation in **MySQL 8.0+** demonstrating ACID-compliant transactions, row-level concurrency locking (`SELECT ... FOR UPDATE`), tiered volume discount calculation, automated audit logging, and window-function revenue analytics.

## Key Features
- **Schema Integrity:** Enforces `CHECK`, `UNIQUE`, `ENUM`, and foreign key constraints across `products`, `orders`, `order_items`, and `order_audit_logs`.
- **Transactional Stock Reservation (`sp_reserve_order_stock`):** Locks inventory rows during checkout to prevent overselling, calculates bulk discounts (`5%` for 10+ units, `10%` for 20+ units, `15%` for 50+ units), and automatically rolls back on insufficient stock.
- **Audit Trail:** Records timestamped status transitions and discount remarks on every reservation.
- **Revenue Analytics:** Uses `JOIN`, `GROUP BY`, and `RANK() OVER (...)` window functions to rank top-performing SKUs by net revenue.

---

## Sample Execution Output

### 1. Updated Inventory Pool (`SELECT * FROM products;`)
| product_id | sku | product_name | unit_price | available_stock | reserved_stock |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | SKU-101 | Enterprise Mechanical Keyboard | 120.00 | 75 | 25 |
| 2 | SKU-102 | 27-Inch 4K IPS Monitor | 350.00 | 38 | 12 |
| 3 | SKU-103 | USB-C Docking Station | 95.00 | 80 | 0 |

### 2. Order State Audit Trail (`SELECT * FROM order_audit_logs;`)
| log_id | order_id | previous_status | new_status | remarks |
| :--- | :--- | :--- | :--- | :--- |
| 1 | 1 | CREATED | RESERVED | Reserved 25 units with 10.00% discount |
| 2 | 2 | CREATED | RESERVED | Reserved 12 units with 5.00% discount |

### 3. Confirmed Order Revenue Ranking (`RANK() OVER`)
| sku | product_name | total_units_sold | net_revenue | revenue_rank |
| :--- | :--- | :--- | :--- | :--- |
| SKU-102 | 27-Inch 4K IPS Monitor | 12 | 3990.00 | 1 |
| SKU-101 | Enterprise Mechanical Keyboard | 25 | 2700.00 | 2 |
