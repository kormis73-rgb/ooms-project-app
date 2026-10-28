-- ======================================================================
-- OOMS (Order & Operations Management System) Migration
-- Add stock_quantity Column & Realtime Inventory Management
-- ======================================================================

-- 1. products 테이블에 stock_quantity 정수형 컬럼 추가 (기본값: 999, NOT NULL)
ALTER TABLE products 
ADD COLUMN IF NOT EXISTS stock_quantity INTEGER NOT NULL DEFAULT 999;

-- 2. farm_code 및 product_name 컬럼 누락 방지 (기존 스키마 호환)
ALTER TABLE products 
ADD COLUMN IF NOT EXISTS farm_code TEXT;

ALTER TABLE products 
ADD COLUMN IF NOT EXISTS product_name TEXT;

ALTER TABLE products 
ADD COLUMN IF NOT EXISTS category TEXT DEFAULT '사과';

ALTER TABLE products 
ADD COLUMN IF NOT EXISTS variety TEXT;

ALTER TABLE products 
ADD COLUMN IF NOT EXISTS spec TEXT;

-- 3. 기존 NULL 레코드 기본 재고 수량 999로 보정
UPDATE products 
SET stock_quantity = 999 
WHERE stock_quantity IS NULL;

-- 4. 재고가 0 이하인 상품 상태를 SOLDOUT(품절)으로 자동 동기화
UPDATE products 
SET status = 'SOLDOUT' 
WHERE stock_quantity <= 0;

-- 5. 원자적 재고 차감을 위한 PostgreSQL 함수 (선택 사항)
CREATE OR REPLACE FUNCTION deduct_product_stock_atomic(
    p_product_id UUID, 
    p_quantity INTEGER
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_current_stock INTEGER;
    v_new_stock INTEGER;
BEGIN
    SELECT stock_quantity INTO v_current_stock 
    FROM products 
    WHERE id = p_product_id 
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product with ID % not found', p_product_id;
    END IF;

    IF v_current_stock < p_quantity THEN
        RAISE EXCEPTION 'Insufficient stock. Current: %, Requested: %', v_current_stock, p_quantity;
    END IF;

    v_new_stock := GREATEST(0, v_current_stock - p_quantity);

    UPDATE products 
    SET stock_quantity = v_new_stock,
        status = CASE WHEN v_new_stock <= 0 THEN 'SOLDOUT' ELSE status END
    WHERE id = p_product_id;

    RETURN v_new_stock;
END;
$$;
