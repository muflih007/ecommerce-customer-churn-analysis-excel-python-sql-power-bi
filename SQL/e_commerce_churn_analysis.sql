create database if not exists ecommerce_churn_db ;

use ecommerce_churn_db ;

select * from clean_customer_master ;
select * from clean_delivered_orders ;
select * from raw_orders ;

select 'raw_orders' as table_name , count(*) as row_count from raw_orders
union all
select 'clean_delivered_orders' ,count(*) from clean_delivered_orders
union all 
select 'clean_customer_master' , count(*) from clean_customer_master ;





# Q1: Revenue Leakage & First-Order Failure Root Cause :

-- Question: "How much revenue are we losing to cancellations and 
-- stockouts by payment method, and how many first-time customers churned 
-- permanently before ever receiving a single package?"

create or replace view vw_revenue_leakage as
with customer_order_seq as (
    select 
        order_id,
        customer_id,
        order_purchase_date,
        payment_type,
        order_status,
        total_order_value,
        row_number() over(partition by customer_id order by  order_purchase_date) as attempt_num,
        SUM(case when order_status = 'delivered' then 1 else 0 end) 
            over(partition by customer_id) as total_delivered_cnt
    from raw_orders
)
select
    payment_type,
    order_status,
    COUNT(order_id) as failed_orders,
    ROUND(SUM(total_order_value), 2) as lost_revenue,
    SUM(case when attempt_num = 1 and total_delivered_cnt = 0 then 1 else 0 end) as permanently_lost_new_customers
from customer_order_seq
where order_status in ('cancelled', 'unavailable')
group by payment_type, order_status
order by lost_revenue desc;


select * from vw_revenue_leakage ;


# Q2: True Behavioral RFM Segmentation (Fixing Additive Scoring Flaws) :



-- Business Question: When we replace flawed additive RFM scoring with 
-- dynamic NTILE(4) quartiles across Recency, Frequency, and Monetary value, 
-- how much revenue is sitting in 'Can't Lose Them' dormant high-spenders?



create or replace view vw_behavioral_rfm as
with customer_metrics as (
    select 
        customer_id,
        DATEDIFF('2024-01-01', MAX(order_purchase_date)) as recency_days,
        COUNT(order_id) as frequency,
        ROUND(SUM(total_order_value), 2) as monetary
    from clean_delivered_orders
    group by customer_id
),
rfm_scores as (
    select 
        *,
        ntile(4) over (order by recency_days desc) as r_score,
        ntile(4) over (order by frequency asc) as f_score,
        ntile(4) OVER (order by monetary asc) as m_score
    from customer_metrics
),
true_segments as (
    select 
        *,
        case 
            when r_score >= 3 and f_score >= 3 and m_score >= 3 then 'Champions'
            when r_score >= 3 and f_score >= 2 then 'Loyal & Active'
            when r_score = 4 and f_score = 1 then 'New / Promising'
            when r_score <= 2 and (f_score >= 3 or m_score >= 3) then 'Cant Lose Them (High-Value Dormant)'
            when r_score = 2 and f_score <= 2 then 'At Risk'
            else 'Hibernating / Lost'
        end as actionable_segment
    from  rfm_scores
)
select 
    actionable_segment,
    count(customer_id) as customer_count,
    round(count(customer_id) * 100.0 / sum(count(customer_id)) over (), 1) as pct_customers,
    round(avg(recency_days), 0) as avg_recency_days,
    round(sum(monetary), 2) AS total_revenue,
    round(sum(monetary) * 100.0 / sum(sum(monetary)) over (), 1) as pct_revenue
from true_segments
group by actionable_segment
order by total_revenue desc;



select * from vw_behavioral_rfm ;




-- Q3: Inter-Purchase Time & The "Golden Window" for Retention Marketing :

-- Business Question: "For repeat customers, how many days pass between 
-- Order #1 -> #2 -> #3, and when should marketing trigger an automated 
-- win-back offer before a buyer goes cold?"



create or replace view vw_interpurchase_gaps as
with ordered_purchases as (
    select 
        customer_id,
        order_purchase_date,
        total_order_value,
        row_number() over (partition by customer_id order by order_purchase_date) as order_seq,
        lag(order_purchase_date) over (partition by customer_id order by order_purchase_date) as prev_order_date
    from clean_delivered_orders
),
gaps as (
    select 
        order_seq,
        datediff(order_purchase_date, prev_order_date) as days_since_prev_order,
        total_order_value
    from ordered_purchases
    where prev_order_date is not null
)
select 
    concat('Order #', order_seq - 1, ' -> Order #', order_seq) as purchase_transition,
    count(*) as transition_count,
    round(avg(days_since_prev_order), 1) as avg_days_between_orders,
    min(days_since_prev_order) as min_days,
    max(days_since_prev_order) as max_days,
    round(avg(total_order_value), 2) as avg_repeat_order_value
from gaps
where order_seq <= 5
group by order_seq
order by order_seq;



select * from vw_interpurchase_gaps ;


-- Q4: First-Order Category Gateway & Churn Attribution :

-- Business Question: "Which initial product categories act as 'leaky buckets' 
-- (acquiring one-time buyers who immediately churn) versus 'sticky gateways' 
-- that drive multi-order Customer Lifetime Value (LTV)?"



create or replace view vw_category_gateway_churn as
with first_order_info as (
    select 
        customer_id,
        first_value(product_category) over (partition by customer_id order by order_purchase_date) as acquisition_category,
        first_value(delivery_days) over (partition by customer_id order by order_purchase_date) as first_delivery_days,
        first_value(review_score) over (partition by customer_id order by order_purchase_date) as first_review_score,
        count(order_id) over (partition by customer_id) as lifetime_orders,
        sum(total_order_value) over (partition by customer_id) as lifetime_revenue,
        datediff('2024-01-01', max(order_purchase_date) over (partition by customer_id)) as recency_days
    from clean_delivered_orders
),
distinct_customers as (
    select distinct * from first_order_info
)
select 
    acquisition_category,
    count(customer_id) as acquired_customers,
    round(avg(first_delivery_days), 1) as avg_first_delivery_days,
    round(avg(first_review_score), 2) as avg_first_review,
    round(sum(case when lifetime_orders = 1 then 1 else 0 end) * 100.0 / count(*), 1) as one_time_buyer_pct,
    round(sum(case when recency_days > 180 then 1 else 0 end) * 100.0 / count(*), 1) as churn_rate_pct,
    round(avg(lifetime_revenue), 2) as avg_customer_ltv
from distinct_customers
group by acquisition_category
order by churn_rate_pct desc;



select * from vw_category_gateway_churn ;


-- Q5: True Cohort Retention Decay Matrix (Month-over-Month) :

-- Business Question: "Using our cleaned true_cohort_month, how does Month-1, 
-- Month-2, Month-3, and Month-6 retention decay across monthly cohorts?"




create or replace view vw_cohort_retention_matrix as
with cohort_base as (
    select 
        customer_id,
        str_to_date(concat(true_cohort_month, '-01'), '%Y-%m-%d') as cohort_date,
        str_to_date(concat(order_month, '-01'), '%Y-%m-%d') as activity_date
    from clean_delivered_orders
),
cohort_index as (
    select 
        date_format(cohort_date, '%Y-%m') as cohort_month,
        timestampdiff(month, cohort_date, activity_date) as month_offset,
        count(distinct customer_id) as active_users
    from cohort_base
    group by cohort_month, month_offset
),
cohort_sizes as (
    select 
        cohort_month,
        active_users as initial_cohort_size
    from cohort_index
    where month_offset = 0
)
select 
    ci.cohort_month,
    cs.initial_cohort_size,
    max(case when ci.month_offset = 1 then round(ci.active_users * 100.0 / cs.initial_cohort_size, 1) else 0 end) as m1_retention_pct,
    max(case when ci.month_offset = 2 then round(ci.active_users * 100.0 / cs.initial_cohort_size, 1) else 0 end) as m2_retention_pct,
    max(case when ci.month_offset = 3 then round(ci.active_users * 100.0 / cs.initial_cohort_size, 1) else 0 end) as m3_retention_pct,
    max(case when ci.month_offset = 6 then round(ci.active_users * 100.0 / cs.initial_cohort_size, 1) else 0 end) as m6_retention_pct
from cohort_index ci
join cohort_sizes cs on ci.cohort_month = cs.cohort_month
group by ci.cohort_month, cs.initial_cohort_size
order by ci.cohort_month;




select * from vw_cohort_retention_matrix ;

# Q6: Regional Logistics Bottlenecks & Freight Margin Erosion :


-- Business Question: Which states suffer from the longest delivery times 
-- and highest freight-to-price ratios, and how does that rank against 
-- state-level revenue and repeat purchase frequency?


create or replace view vw_regional_logistics as
with state_kpis as (
    select 
        customer_state,
        count(distinct customer_id) as unique_customers,
        count(order_id) as total_orders,
        round(sum(total_order_value), 2) as total_revenue,
        round(avg(delivery_days), 1) as avg_delivery_days,
        round(avg(freight_value / price) * 100, 1) as freight_to_price_pct,
        round(avg(review_score), 2) as avg_review_score
    from clean_delivered_orders
    group by customer_state
)
select 
    *,
    round(total_orders * 1.0 / unique_customers, 2) as orders_per_customer,
    rank() over (order by avg_delivery_days desc) as slowest_delivery_rank,
    rank() over (order by total_revenue desc) as revenue_rank
from state_kpis
order by total_revenue desc;


select * from vw_regional_logistics ;

