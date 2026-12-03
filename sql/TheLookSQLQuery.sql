use TheLook

go
---checking numbers of rows in every table
select COUNT(*) as dis from distribution_centers
select COUNT(*) as users from users
select COUNT(*) as pro from products
select COUNT(*) as inv from inventory_items
select COUNT(*) as orditm from order_items
select COUNT(*) as ord from orders
select COUNT(*) as even from events

--- Top 10 Users 

select top 10 u.user_id , CONCAT(u.first_name,' ' ,u.last_name) as fullName , COUNT(o.order_id) as numOfOrders , 
sum(o.num_of_item) as numOfItems 
from users as u
join orders as o on u.user_id = o.user_id
where o.status = 'Complete' or o.status = 'shipped'
group by u.user_id , u.first_name , u.last_name
order by numOfOrders desc , numOfItems desc

--- Monthly Revenue

SELECT
    DATEFROMPARTS(YEAR(o.created_at), MONTH(o.created_at), 1) AS month_start,
    SUM(oi.sale_price) AS confirmed_revenue
FROM orders o
JOIN order_items oi
    ON oi.order_id = o.order_id
WHERE oi.status IN ('Complete', 'Shipped')
GROUP BY DATEFROMPARTS(YEAR(o.created_at), MONTH(o.created_at), 1)
ORDER BY month_start;

SELECT
    FORMAT(o.created_at, 'MMMM-yyyy') AS month_label,
    SUM(oi.sale_price) AS confirmed_revenue
FROM orders o
JOIN order_items oi
    ON oi.order_id = o.order_id
WHERE oi.status IN ('Complete', 'Shipped')
GROUP BY
    YEAR(o.created_at),
    MONTH(o.created_at),
    FORMAT(o.created_at, 'MMMM-yyyy')
ORDER BY
    YEAR(o.created_at),
    MONTH(o.created_at);

    --- Order Status

select o.status , COUNT(o.order_id) as numOfOrders ,
CAST(COUNT(o.order_id) * 100 / SUM(COUNT(o.order_id)) over() as decimal(5,2)) as percentageOfOrder
from orders as o
group by o.status
order by numOfOrders

--- Confirmed Revenue View

create view vw_confirmed_revenue as
    select o.order_id , oi.product_id , o.user_id ,oi.status, o.created_at as order_date , oi.shipped_at,
        oi.delivered_at,o.num_of_item,oi.sale_price
    from orders as o
    join order_items as oi on o.order_id = oi.order_id
    where oi.status in ('Complete', 'Shipped')

select * from vw_confirmed_revenue

--- Potential Revenue View

create view vw_potential_revenue as
    select o.order_id , oi.product_id , o.user_id ,oi.status, o.created_at as order_date ,o.num_of_item,oi.sale_price
    from orders as o
    join order_items as oi on o.order_id = oi.order_id
    where oi.status = 'processing'

select * from vw_potential_revenue

--- Returned View

create view vw_returns as

    select o.order_id , oi.product_id , o.user_id ,oi.status, o.created_at as order_date , oi.shipped_at,
        oi.delivered_at,oi.returned_at,o.num_of_item,oi.sale_price
    from orders as o
    join order_items as oi on o.order_id = oi.order_id
    where oi.status = 'Returned' 

select * from vw_returns


--- Cancelled View

create view vw_cancelled as

    select o.order_id , oi.product_id , o.user_id ,oi.status, o.created_at as order_date 
    from orders as o
    join order_items as oi on o.order_id = oi.order_id
    where oi.status = 'cancelled' 

select * from vw_cancelled

--- Sum of every type of revenue

select 
    (select SUM(sale_price) from vw_confirmed_revenue) as confirmed_revenue,
    (select SUM(sale_price) from vw_potential_revenue) as potential_revenue,
    (select SUM(sale_price) from vw_returns) as returned_sale_price,
    (select COUNT(*) from vw_returns) as returned_orders,
    (select COUNT(*) from vw_cancelled) as cancelled_orders


select 
    (select COUNT(*) from vw_confirmed_revenue) as confirmed_rows,
    (select COUNT(*) from vw_potential_revenue) as potential_rows,
    (select COUNT(*) from vw_returns) as returned_rows,
    (select COUNT(*) from vw_cancelled) as cancelled_rows


---- Confirmed Revenue Views
---- 1 Confirmed Revenue Growth Rate
create view vw_conf_revenue_growth_rate as

    with MonthlyRevenue as
    (
        select 
            FORMAT(min(cr.order_date), 'MMMM-yyyy') as Month_label,
            DATEFROMPARTS(YEAR(cr.order_date), MONTH(cr.order_date), 1) as Month_start,
            SUM(cr.sale_price) as Monthly_Revenue
        from vw_confirmed_revenue as cr
        group by
            YEAR(cr.order_date),
            MONTH(cr.order_date)
   
    ), RateMonthlyRevenue as (
        select Month_label , Monthly_Revenue,Month_start,
        LAG(Monthly_Revenue,1) over(order by Month_start) as Past_Revenue
        from MonthlyRevenue
    ) select 
        Month_label,Month_start,Monthly_Revenue,
        cast(
            round (((Monthly_Revenue - Past_Revenue) / NULLIF(Past_Revenue, 0)) * 100,2)
            as decimal(10,2)) Growth_Rate
        from RateMonthlyRevenue 
        
select * from vw_conf_revenue_growth_rate order by Month_start

--- 2 Top products in confirmed revenue
create view vw_confirmedTopProductRevenue as  
with TopProduct as(
    select  
        FORMAT(cr.order_date,'MMMM-yyyy') as Month_label,p.category,sum(cr.sale_price) Total_Revenue,
        DATEFROMPARTS(YEAR(cr.order_date),MONTH(cr.order_date),1) as Month_start
    from vw_confirmed_revenue as cr
    join products as p on p.id=cr.product_id
    group by 
        YEAR(cr.order_date),
        MONTH(cr.order_date),
        FORMAT(cr.order_date, 'MMMM-yyyy'),
        p.category
   
), TopProductRank as (
select Month_label,Month_start,category,Total_Revenue,
    RANK() over (partition by Month_start order by Total_revenue desc) as Category_Rank
from TopProduct
 
) select *
    from TopProductRank
    where Category_Rank = 1
    
select * from vw_confirmedTopProductRevenue order by Month_start


---- Recency,Frequency and Monetary

create view vw_RFM as
    with user_last_order as (
        select user_id,MAX(order_date) as last_order
        from vw_confirmed_revenue
        group by user_id
    
    ),diff_order_date as (
        select user_id,last_order,
            datediff(day,last_order,(select MAX(order_date) from vw_confirmed_revenue)) as Recency
        from user_last_order
    ), user_orders as (
        select user_id , count(distinct order_id) as Frequency
        from vw_confirmed_revenue
        group by user_id
    ), user_paid as (
         select user_id , sum(sale_price) as Monetary
        from vw_confirmed_revenue 
        group by user_id
    ), rfm_base as(
        select 
            r.user_id,r.Recency,f.Frequency,m.Monetary
        from diff_order_date as r
        join user_paid as m on r.user_id = m.user_id
        join user_orders as f on r.user_id = f.user_id
    ),
    rfm_scored as (
        select 
            user_id, Recency, Frequency, Monetary,
            NTILE(5) over (order by Recency desc, user_id) as R_Score,
            NTILE(5) over (order by Frequency asc, user_id) as F_Score,
            NTILE(5) over (order by Monetary asc, user_id) as M_Score
        from rfm_base
    )
    select *
    from rfm_scored


    select * from vw_RFM where Recency = 0

---RFM_Segment
create view RFM_Segment as
select *,
    case  when R_Score >= 4 and F_Score >= 4 and M_score >= 4 then 'Champion'
          when R_Score >=4 and F_Score <= 2 and M_score <= 2 then 'New Customer'
          when R_Score <= 2 and F_Score >= 4 and M_score >= 4 then 'At Risk'
          when R_Score <= 2 and F_Score <= 2 and M_score <= 2 then 'Lost'
          else 'Other'
          end
     as RFM_Segment
from vw_RFM

---- Cohort Retention

create view vw_Cohort_Retention as
with FirstOrder as (
    select 
        user_id, 
        MIN(order_date) as first_order,
        DATEFROMPARTS(YEAR(MIN(order_date)), MONTH(MIN(order_date)), 1) as Cohort_Month
    from vw_confirmed_revenue
    group by user_id
),
OrderCohort as (
    select 
        cr.user_id,
        f.Cohort_Month,
        DATEDIFF(month, f.first_order, cr.order_date) as Cohort_Index
    from vw_confirmed_revenue as cr
    join FirstOrder as f on f.user_id = cr.user_id
)
select 
    Cohort_Month,
    Cohort_Index,
    COUNT(distinct user_id) as num_customers
from OrderCohort
group by Cohort_Month, Cohort_Index


select * from vw_Cohort_Retention order by Cohort_Month

---- Return rate 
create view vw_ReturnRate as

with ShippedItems as(
    select 
        DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1) as Order_Month,
        count(*) as Shipped_Items
    from vw_confirmed_revenue
    group by YEAR(order_date), MONTH(order_date)
), ReturnedItems as(

    select 
        DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1) as Order_Month,
        count(*) as Returned_Items
    from vw_returns
    group by YEAR(order_date), MONTH(order_date)
) select 
    COALESCE(s.Order_Month, r.Order_Month) as Order_Month,
    ISNULL(s.Shipped_Items, 0) as Shipped_Items,
    ISNULL(r.Returned_Items, 0) as Returned_Items,
    CAST(
        ISNULL(r.Returned_Items, 0) * 100.0 
        / NULLIF(ISNULL(s.Shipped_Items, 0) + ISNULL(r.Returned_Items, 0), 0) 
        as decimal(5,2)
    ) as Return_Rate
from ShippedItems as s
full join ReturnedItems as r on s.Order_Month = r.Order_Month

select * from vw_ReturnRate order by Order_Month

---Average delivery time
create view vw_Average_delivery_days as
    with Delivered as(
    select * 
    from vw_confirmed_revenue
    where delivered_at is not null
    ), daysToDeliver as (
        select order_id,DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1) as Order_Month,
        cast(DATEDIFF(DAY,shipped_at,delivered_at) as decimal(10,2) )as Delivery_Days
        from Delivered
    )select Order_Month,AVG(Delivery_Days) as Avg_Delivery_Days
    from daysToDeliver
    group by Order_Month


--- Funnel
    
    -- 1 Event types

select distinct event_type, count(*) as num_events
from events
group by event_type
order by num_events desc

    -- 2 Null Users

select 
    event_type,
    count(*) as total_events,
    count(user_id) as events_with_user,
    count(distinct user_id) as distinct_users
from events
group by event_type
order by distinct_users desc

    -- 3 checking all users in events
select 
    count(distinct case when event_type = 'product' then user_id end) as has_product,
    count(distinct case when event_type = 'department' then user_id end) as has_department,
    count(distinct case when event_type = 'cart' then user_id end) as has_cart,
    count(distinct case when event_type = 'purchase' then user_id end) as has_purchase,
    count(distinct case when event_type in ('product','department','cart','purchase') then user_id end) as has_any
from events
where user_id is not null

    --- 4 the final funnel

select 
    event_type,
    count(*) as total_events,
    count(distinct user_id) as distinct_known_users,
    CAST(count(*) * 1.0 / NULLIF(count(distinct user_id), 0) as decimal(10,2)) as avg_events_per_user
from events
where user_id is not null
group by event_type


create view vw_user_event_activity as
select 
    event_type,
    count(*) as total_events,
    count(distinct user_id) as distinct_known_users,
    CAST(count(*) * 1.0 / NULLIF(count(distinct user_id), 0) as decimal(10,2)) as avg_events_per_user
from events
where user_id is not null
group by event_type