{# Materialized as incremental to only process new or updated records #}
{# Added partition_by for order_date to help in decreasing latency and cost #}
{# This will be most felt when the data scales to massive volumes #}
{{
    config(
        materialized = 'incremental',
        unique_key = ['order_date', 'channel'],

        partition_by={
            'field': 'order_date',
            'data_type': 'date',
            'granularity': 'day'
        }
    )
}}

WITH orders AS (
    SELECT 
        order_date,
        channel,

        order_id,
        status,
        quantity,
        is_first_order,
        (unit_price * quantity) - discount_amount AS net_revenue

    {# Used source() to avoid having to hard-code table names and enable data lineage tracking #}
    FROM {{ source('silver', 'orders') }}
    
    {# This will only process new or updated records based on latest watermark (order_date) #}
    {% if is_incremental() %}
        WHERE order_date >= (SELECT MAX(order_date) FROM {{ this }})
    {% endif %}
)

SELECT
    order_date,
    channel,

    -- Counts regardless of status
    COUNT(DISTINCT order_id) AS total_orders,
    
    -- Definition states that cancelled and pending orders should be excluded
    ROUND(
        SUM(
            CASE 
                WHEN status NOT IN ('cancelled', 'pending') THEN net_revenue 
                ELSE 0 
            END
        ), 2
    ) AS total_revenue,
    
    -- Units refers to each physical item in a basket, not to be confused with product line
    SUM(quantity) AS total_units_sold,
    
    -- Will only count orders from first time buyers
    -- Nulls (if not the first order) will not be counted
    COUNT(DISTINCT 
        CASE 
            WHEN is_first_order THEN order_id 
        END
    ) AS new_customer_orders,
    
    -- Formula: returned / (completed + returned)
    -- Used SAFE_DIVIDE() to handle division by zero errors
    -- Used COALESCE() for imputing null values so they don't show up in downstream
    -- Round to 4 decimal places (so that when displayed as percentage it becomes xx.xx%)
    ROUND(
        COALESCE(
            SAFE_DIVIDE(
                COUNT(DISTINCT CASE WHEN status = 'returned' THEN order_id END),
                COUNT(DISTINCT CASE WHEN status IN ('completed', 'returned') THEN order_id END)
            ), 0.0
        ), 4
    ) AS return_rate

FROM orders
GROUP BY 1, 2
