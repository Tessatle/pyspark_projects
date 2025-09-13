drop table if exists detn.tigr_promo_effectiveness_analysis;

select * from detn.tigr_promo_effectiveness_analysis;

create table if not exists detn.tigr_promo_effectiveness_analysis(
	analysis_id serial primary key,
	promo_id integer,
	promo_name varchar(50),
	discount_percent decimal(10, 2),
	start_date date,
	end_date date,
	promo_duration_days integer,
	total_sales_quantity integer,
	total_revenue decimal(10, 2),
	avg_daily_sales decimal(10, 2),
	avg_daily_revenue decimal(10, 2),
	unique_customers_count integer,
	unique_products_count integer,
	unique_stores_count integer,
	conversion_rate decimal(10, 2),
	effectiveness_ratio decimal(10, 2),
	revenue_per_day decimal(10, 2),
	category_id integer,
	category_name varchar(50),
	department_id integer,
	department_name varchar(50),
	region varchar(50),
	loyalty_level integer,
	group_sales_quantity integer,
	group_revenue decimal(10, 2),
	group_sales_ratio decimal(10, 2),
	calculation_date date,
	etl_version integer
);
with proms_info as (
select
	prom.promo_id,
	prom.promo_name,
	prom.discount_percent,
	prom.start_date::date as start_date,
	prom.end_date::date as end_date,
	prom.end_date::date - prom.start_date::date + 1 as promo_duration_days,
	sum(sal.quantity) as total_sales_quantity,
	sum(sal.quantity * prod.price * (1 - prom.discount_percent/100)) as total_revenue,
	count(distinct sal.customer_id) as unique_customers_count,
	count(distinct sal.product_id) as unique_products_count,
	count(distinct sal.store_id) as unique_stores_count
from 
	sales.promotions as prom
	left join sales.sales as sal
		on prom.promo_id = sal.promo_id
	left join sales.products as prod
		on sal.product_id = prod.product_id and prod.is_current = 1
where 
	prom.is_current = 1
group by 
	1, 2, 3, 4, 5, 6),
category_info as (
select 
	prom.promo_id,
	cat.category_id,
	cat.category_name,
	cat.department_id,
	dep.department_name,
	sum(sal.quantity) as category_sales_quantity,
	sum(sal.quantity * prod.price * (1 - prom.discount_percent/100)) as category_revenue
from 
	sales.promotions as prom
	left join sales.sales as sal
		on prom.promo_id = sal.promo_id
	left join sales.products as prod
		on sal.product_id = prod.product_id and prod.is_current = 1
	left join sales.categories as cat
		on prod.category_id = cat.category_id and cat.is_current = 1
	left join sales.departments as dep
		on cat.department_id = dep.department_id and dep.is_current = 1
where 
	prom.is_current = 1
group by 
	1, 2, 3, 4, 5),
region_info as (
select 
	prom.promo_id,
	stor.region,
	sum(sal.quantity) as region_sales_quantity,
	sum(sal.quantity * prod.price * (1 - prom.discount_percent/100)) as region_revenue
from 
	sales.promotions as prom
	left join sales.sales as sal on prom.promo_id = sal.promo_id
	left join sales.products as prod on sal.product_id = prod.product_id and prod.is_current = 1
	left join sales.stores as stor on sal.store_id = stor.store_id and stor.is_current = 1
where 
	prom.is_current = 1
group by 
	1, 2),
loyalty_info as (
select 
	prom.promo_id,
	cus.loyalty_level::integer,
	sum(sal.quantity) as loyalty_sales_quantity,
	sum(sal.quantity * prod.price * (1 - prom.discount_percent/100)) as loyalty_revenue
from
	sales.promotions as prom
	left join sales.sales as sal on prom.promo_id = sal.promo_id
	left join sales.products as prod on sal.product_id = prod.product_id and prod.is_current = 1
	left join sales.customers as cus on sal.customer_id = cus.customer_id and cus.is_current = 1
where 
	prom.is_current = 1
group by 
	1, 2)
insert into detn.tigr_promo_effectiveness_analysis(
	promo_id,
	promo_name,
	discount_percent,
	start_date,
	end_date,
	promo_duration_days,
	total_sales_quantity,
	total_revenue,
	avg_daily_sales,
	avg_daily_revenue,
	unique_customers_count,
	unique_products_count,
	unique_stores_count,
	conversion_rate,
	effectiveness_ratio,
	revenue_per_day,
	category_id,
	category_name,
	department_id,
	department_name,
	region,
	loyalty_level,
	group_sales_quantity,
	group_revenue,
	group_sales_ratio,
	calculation_date,
	etl_version)
select
    pri.promo_id,
    pri.promo_name,
    pri.discount_percent,
    pri.start_date,
    pri.end_date,
    pri.promo_duration_days,
    pri.total_sales_quantity,
    pri.total_revenue,
    1.0 * pri.total_sales_quantity / count(distinct date) as avg_daily_sales,
    1.0 * pri.total_revenue / count(distinct date) as avg_daily_revenue,
    pri.unique_customers_count,
    pri.unique_products_count,
    pri.unique_stores_count,
    100.0 * pri.unique_customers_count / nullif((select count(distinct customer_id) from sales.sales), 0) as conversion_rate,
    1.0 * pri.total_revenue / sum(sal.quantity * prod.price) as effectiveness_ratio,
    1.0 * pri.total_revenue / pri.promo_duration_days as revenue_per_day,
    ci.category_id,
    ci.category_name,
    ci.department_id,
    ci.department_name,
    ri.region,
    li.loyalty_level,
    coalesce(ci.category_sales_quantity, ri.region_sales_quantity, li.loyalty_sales_quantity) AS group_sales_quantity,
    coalesce(ci.category_revenue, ri.region_revenue, li.loyalty_revenue) AS group_revenue,
    100.0 * coalesce(ci.category_sales_quantity, ri.region_sales_quantity, li.loyalty_sales_quantity) / pri.total_sales_quantity as group_sales_ratio,
    now()::date as calculation_date,
	coalesce((select max(etl_version) from detn.tigr_promo_effectiveness_analysis), 0) + 1 as etl_version
from
	proms_info as pri
    left join category_info as ci
    	on pri.promo_id = ci.promo_id
    left join region_info as ri
    	on pri.promo_id = ri.promo_id
    left join loyalty_info as li
    	on pri.promo_id = li.promo_id
    left join sales.sales sal
    	on pri.promo_id = sal.promo_id
    left join sales.products as prod
    	on sal.product_id = prod.product_id and prod.is_current = 1
group by
	1, 2, 3, 4, 5, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27;