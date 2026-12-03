-- Business question: How much confirmed revenue each month?
-- Source: vw_confirmed_revenue (orders JOIN order_items, status IN ('Complete', 'Shipped'))
-- Revenue = SUM(sale_price). Do NOT multiply by num_of_item.
-- Month is taken from order_date (= orders.created_at).
-- Month label is MM-YYYY, e.g. 01-2019, as Ahmed asked — not 2019-01-01 and not January-2019.
-- Fix for Msg 8120: do NOT put FORMAT(order_date) in the GROUP BY.
-- Group only by YEAR and MONTH, and get the label from MIN(order_date),
-- because MIN() is an aggregate function, so it is allowed in the SELECT list.

SELECT
    FORMAT(MIN(cr.order_date), 'MM-yyyy') AS Month_label,
    SUM(cr.sale_price) AS Monthly_Revenue
FROM vw_confirmed_revenue AS cr
GROUP BY
    YEAR(cr.order_date),
    MONTH(cr.order_date)
ORDER BY
    YEAR(cr.order_date),
    MONTH(cr.order_date);
