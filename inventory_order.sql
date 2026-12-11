-- ============================================================================
-- Inventory & Order Management Database Engine (MySQL 8.0+)
-- ============================================================================

CREATE DATABASE IF NOT EXISTS inventory_order_db;
USE inventory_order_db;

-- 1. Schema Setup
CREATE TABLE products (
    product_id INT PRIMARY KEY AUTO_INCREMENT,
    sku VARCHAR(50) UNIQUE NOT NULL,
    product_name VARCHAR(150) NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL CHECK (unit_price >= 0),
    available_stock INT NOT NULL DEFAULT 0 CHECK (available_stock >= 0),
    reserved_stock INT NOT NULL DEFAULT 0 CHECK (reserved_stock >= 0),
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE orders (
    order_id INT PRIMARY KEY AUTO_INCREMENT,
    customer_name VARCHAR(120) NOT NULL,
    order_status ENUM('CREATED', 'RESERVED', 'CONFIRMED', 'CANCELLED') NOT NULL DEFAULT 'CREATED',
    discount_rate DECIMAL(5, 2) NOT NULL DEFAULT 0.00,
    total_amount DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE order_items (
    order_item_id INT PRIMARY KEY AUTO_INCREMENT,
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL CHECK (quantity > 0),
    unit_price DECIMAL(10, 2) NOT NULL,
    FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    FOREIGN KEY (product_id) REFERENCES products(product_id)
);

CREATE TABLE order_audit_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    order_id INT NOT NULL,
    previous_status VARCHAR(20),
    new_status VARCHAR(20) NOT NULL,
    remarks VARCHAR(255),
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
);

-- 2. Seed Sample Data
INSERT INTO products (sku, product_name, unit_price, available_stock, reserved_stock) VALUES
('SKU-101', 'Enterprise Mechanical Keyboard', 120.00, 100, 0),
('SKU-102', '27-Inch 4K IPS Monitor', 350.00, 50, 0),
('SKU-103', 'USB-C Docking Station', 95.00, 80, 0);

INSERT INTO orders (customer_name, order_status) VALUES
('Apex Tech Solutions', 'CREATED'),
('Northstar Logistics', 'CREATED');

-- 3. Transactional Stock Reservation & Tiered Volume Discount Procedure
DELIMITER //

CREATE PROCEDURE sp_reserve_order_stock (
    IN p_order_id INT,
    IN p_product_id INT,
    IN p_quantity INT
)
BEGIN
    DECLARE v_avail INT;
    DECLARE v_price DECIMAL(10, 2);
    DECLARE v_discount DECIMAL(5, 2) DEFAULT 0.00;
    DECLARE v_subtotal DECIMAL(12, 2);

    START TRANSACTION;

    -- Lock product row to prevent race conditions during stock check
    SELECT available_stock, unit_price 
    INTO v_avail, v_price
    FROM products
    WHERE product_id = p_product_id
    FOR UPDATE;

    IF v_avail < p_quantity THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Insufficient available stock to reserve order';
    ELSE
        -- Apply tiered volume discount rules
        IF p_quantity >= 50 THEN
            SET v_discount = 15.00;
        ELSEIF p_quantity >= 20 THEN
            SET v_discount = 10.00;
        ELSEIF p_quantity >= 10 THEN
            SET v_discount = 5.00;
        END IF;

        SET v_subtotal = (v_price * p_quantity) * (1 - (v_discount / 100));

        -- Update inventory pool
        UPDATE products
        SET available_stock = available_stock - p_quantity,
            reserved_stock = reserved_stock + p_quantity
        WHERE product_id = p_product_id;

        -- Insert order item & update order totals
        INSERT INTO order_items (order_id, product_id, quantity, unit_price)
        VALUES (p_order_id, p_product_id, p_quantity, v_price);

        UPDATE orders
        SET order_status = 'RESERVED',
            discount_rate = v_discount,
            total_amount = total_amount + v_subtotal
        WHERE order_id = p_order_id;

        -- Record state transition in audit log
        INSERT INTO order_audit_logs (order_id, previous_status, new_status, remarks)
        VALUES (p_order_id, 'CREATED', 'RESERVED', CONCAT('Reserved ', p_quantity, ' units with ', v_discount, '% discount'));

        COMMIT;
    END IF;
END //

DELIMITER ;

-- 4. Execute Procedure & Confirm Orders
CALL sp_reserve_order_stock(1, 1, 25); -- 25 keyboards -> 10% discount
CALL sp_reserve_order_stock(2, 2, 12); -- 12 monitors -> 5% discount

UPDATE orders SET order_status = 'CONFIRMED' WHERE order_id IN (1, 2);

-- 5. Verification & Analytical Queries
SELECT * FROM products;
SELECT * FROM order_audit_logs;

SELECT 
    p.sku,
    p.product_name,
    SUM(oi.quantity) AS total_units_sold,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - o.discount_rate / 100)), 2) AS net_revenue,
    RANK() OVER (ORDER BY SUM(oi.quantity * oi.unit_price) DESC) AS revenue_rank
FROM products p
JOIN order_items oi ON p.product_id = oi.product_id
JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_status = 'CONFIRMED'
GROUP BY p.product_id, p.sku, p.product_name;
