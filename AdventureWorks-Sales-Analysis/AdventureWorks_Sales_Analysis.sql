-- =====================================================
-- AdventureWorks Sales Performance Analysis (MySQL)
-- =====================================================
-- OBJECTIVE: To look at the sales data from Jan 2020 to Jun 2022 and find out what drives revenue and profit,
-- which products and regions do best, how returns affect bikes, and how much we depend on a few customers.
--
-- METRICS: Revenue = quantity x product price | Profit = quantity x (price - cost)
-- DATA: 2020-01-01 to 2022-06-30 (2022 is a half year)
--
-- =====================================================
-- DATA CLEANING
-- =====================================================
Use Adventure_database;

-- CREATE WORKING COPIES --
-- Dropped first, so the file can be run again from the top.
DROP TABLE IF EXISTS sales_clean;
DROP TABLE IF EXISTS customer_clean;
DROP TABLE IF EXISTS returns_clean;

CREATE TABLE sales_clean    as select * from sales_data;
CREATE TABLE customer_clean as select * from customer_lookup;
CREATE TABLE returns_clean  as select * from returns_data;

-- FIXING COLUMN NAMES --
Alter table sales_clean
rename column `ï»¿OrderDate` to Order_date;

-- FIXING DATE TYPES --
-- Dates loaded as text format, it can mislead grouping and sorting by monthly/yearly --
SET SQL_SAFE_UPDATES = 0;

UPDATE sales_clean
Set order_date = str_to_date(order_date, '%m/%d/%Y'),
StockDate = str_to_date(StockDate, '%m/%d/%Y')
Where order_date like '%/%';

Alter table sales_clean
modify order_date date;
Alter table sales_clean
modify StockDate date;

UPDATE returns_clean
Set ReturnDate = str_to_date(ReturnDate, '%m/%d/%Y')
Where ReturnDate like '%/%';

Alter table returns_clean
modify ReturnDate date;

-- Note: data ends 2022-06-30, so 2022 is a partial year.

-- HANDLING MISSING VALUES --
Select
sum(Gender is null or Gender = '') as missing_gender,
sum(Prefix is null or Prefix = '') as missing_prefix,
count(*) as total_customers
from customer_clean;

SET SQL_SAFE_UPDATES = 0;

UPDATE customer_clean
Set Gender = 'Unknown'
Where Gender in ('NA', 'N/A');


-- REMOVING EMPTY CUSTOMER ROWS (3 rows with no customer key) --
Delete from customer_clean
where customerkey is null;

SET SQL_SAFE_UPDATES = 1;
-- =====================================================
-- VALIDATION
-- =====================================================
-- Repeated rows checking
Select orderNumber, ProductKey, OrderLineItem,
count(*)
from sales_clean
group by orderNumber, ProductKey, OrderLineItem
having count(*) > 1;

Select 
Sum(p.productkey is NULL ) as missing_products,
Sum(c.customerkey is null ) as missing_customers
from sales_clean s
left join product_lookup p on s.productkey = p.productkey
left join customer_clean c on s.customerkey = c.customerkey;

Select 
min(orderquantity) as small_qty,
sum(StockDate > order_date) as stock_after_order
from sales_clean;

-- NOTE: No repeated sales rows, no sales missing a product or customer, so the data is reliable for analysis.

-- =====================================================
-- BUSINESS ANALYSIS
-- =====================================================
-- Q1.Overall business by total_orders, revenue, profit and average_order_value
Select 
Count(distinct orderNumber) as total_orders,
Round(sum(s.orderQuantity * p.productPrice),2) as total_revenue,
Round(sum(s.orderQuantity * (p.productPrice - p.productcost)),2) as profit,
Round(sum(s.orderQuantity * p.productPrice) / 
Count(distinct orderNumber),2) as avg_order_value
from sales_clean s
join product_lookup p 
on P.productkey = s.productkey;
-- INSIGHT : 25,164 orders brought $24.9M revenue and $10.5M profit, a 42% margin.

-- Q2: Monthly revenue and profit trend from January 2020 to June 2022.
Select Year(s.order_date) as year,
Month(s.order_date) as month,
Round(sum(s.orderquantity * p.productprice),2) as total_revenue,
Round(sum(s.orderQuantity * (p.productPrice - p.productcost)),2) as profit,
Round(100*(sum(s.orderquantity * (p.productPrice - p.productcost)) /sum(s.orderquantity * p.productprice)),2) as profit_margin
from sales_clean s
join product_lookup p
on p.productkey = s.productkey
group by Year(s.order_date),
Month(s.order_date)
order by year, month;
-- INSIGHT : Monthly revenue grew about 4 times, from $0.43M in Jan 2021 to $1.83M in Jun 2022, with margin steady at 40-43%.

-- Q3: Top 10 products with their revenue and profit.
Select p.productkey,
p.productname,
pc.categoryname,
Sum(s.orderquantity) as total_units_sold,
Round(sum(s.orderquantity * p.productprice),2) as total_revenue,
Round(sum(s.orderquantity * (p.productprice - p.productcost)),2) as profit
from product_lookup p
join sales_clean s
on p.productkey = s.productkey
join product_subcategories_lookup ps
on p.productsubcategorykey = ps.productsubcategorykey
join product_categories_lookup pc
on ps.productcategorykey = pc.productcategorykey
group by p.productkey,
p.productname,
pc.categoryname
order by total_revenue desc
limit 10;
-- INSIGHT : The top 10 products are all bikes and bring 39% of revenue, led by Mountain-200.

-- Q4: Revenue and Profit by country and region. 
Select t.country,
t.region,
sum(s.orderquantity) as total_units_sold,
Round(sum(s.orderquantity * p.productprice),2) as total_revenue,
Round(sum(s.orderquantity * (p.productprice - p.productcost)),2) as profit,
Round(100* sum(s.orderquantity * (p.productprice - p.productcost))/
sum(s.orderquantity * p.productprice),2) as profit_margin
from sales_clean s
join product_lookup p
on p.productkey = s.productkey
join territory_lookup t
on t.salesterritorykey = s.territorykey
group by t.country,
t.region
order by total_revenue desc
limit 10;
-- INSIGHT : Australia is the biggest region (29.8% of revenue), followed by US Southwest and Northwest.

-- Q5: Top 10 subcategories by Profit and Revenue.
Select pc.categoryname,
ps.subcategoryname,
Sum(s.orderquantity) as units_sold,
Round(sum(s.orderquantity * p.productprice),2) as total_revenue,
Round(sum(s.orderquantity * (p.productprice - p.productcost)),2) as profit,
Round(sum(s.orderquantity * (p.productprice - p.productcost)* 100)
/ sum(s.orderquantity * p.productprice),2) as profit_margin
from sales_clean s
join product_lookup p 
on p.productkey = s.productkey
join product_subcategories_lookup ps
on p.productsubcategorykey = ps.productsubcategorykey
join product_categories_lookup pc
on ps.productcategorykey = pc.productcategorykey
group by pc.categoryname,
ps.subcategoryname
order by profit desc
limit 10;
-- INSIGHT : Bikes make 93% of profit, and Mountain bikes have the best bike margin (45.8%).

-- Q6: Return rate by category (Percentage of returned units of Sold units). 
With Sold as 
(
Select pc.categoryname,
Sum(s.orderquantity) as units_sold
from sales_clean s
join product_lookup p 
on p.productkey = s.productkey
join product_subcategories_lookup ps
on p.productsubcategorykey = ps.productsubcategorykey
join product_categories_lookup pc
on ps.productcategorykey = pc.productcategorykey
group by pc.categoryname),
Returned as
(
Select pc.categoryname,
Sum(r.returnquantity) as units_returned
from returns_clean r
join product_lookup p 
on r.productkey = p.productkey
join product_subcategories_lookup ps
on p.productsubcategorykey = ps.productsubcategorykey
join product_categories_lookup pc
on ps.productcategorykey = pc.productcategorykey
group by pc.categoryname)
Select sold.categoryname,
sold.units_sold,
coalesce(returned.units_returned,0) as units_returned,
Round((coalesce(returned.units_returned,0)*100)/ sold.units_sold,2) as return_rate_pct
from sold 
left join returned 
on sold.categoryname = returned.categoryname
order by return_rate_pct desc;
-- INSIGHT : Bikes have the highest return rate (3.08%), and since they cost the most, their returns hurt most.

-- Q7b: Revenue for each year (Jan-Jun only) and its growth percentage over the previous year.
Select year(s.order_date) as year,
Sum(s.orderquantity) as units,
Round(sum(s.orderquantity * p.productprice),2) as revenue,
Round(sum(s.orderquantity * p.productprice) / sum(s.orderquantity),2) as revenue_per_unit
from sales_clean s
join product_lookup p on s.productkey = p.productkey
where month(s.order_date) <= 6
group by year(s.order_date)
order by year;
-- INSIGHT : Jan-Jun 2021 units rose 46% but revenue per unit fell 46%, so the drop came from selling cheaper bikes, not fewer sales.

-- Q8: Share of customers who ordered more than once. 
With unique_orders as
(Select customerkey,
Count(distinct ordernumber) as total_orders
from sales_clean
group by customerkey
)
Select 
count(*) as total_customers,
Sum(total_orders > 1) as repeated_customers,
Round(100 *sum(total_orders > 1)/count(*),2) as repeated_pct
from unique_orders;
-- INSIGHT : Only 34% of customers ordered more than once.

-- Q9: Top three products by revenue within each category. 
With products as
(
Select pc.categoryname,
p.productname,
Sum(s.orderquantity * p.productprice) as revenue
from sales_clean s 
join product_lookup p
on p.productkey = s.productkey
join product_subcategories_lookup ps
on p.productsubcategorykey = ps.productsubcategorykey
join product_categories_lookup pc
on pc.productcategorykey = ps.productcategorykey
group by pc.categoryname,
p.productname)
Select categoryname, productname, round(revenue,2) as revenue, rnk
from (
select categoryname, 
productname,
revenue,
Dense_rank() over(partition by categoryname order by revenue desc)
as rnk
from products) t
where rnk <= 3
order by categoryname, rnk ;
-- INSIGHT : Mountain-200 leads in bikes, Fender Set in accessories, and AWC Logo Cap in clothing.

-- Q10: Customers grouped by total spend (High 2000+, Medium 500-1999, Low under 500) with each group's share of revenue.
with spend as
(
  SELECT CustomerKey, SUM(s.OrderQuantity * p.ProductPrice) AS total_spent
  FROM sales_clean s
  JOIN product_lookup p ON s.ProductKey = p.ProductKey
  GROUP BY CustomerKey
  ),
  grouped as
  (Select total_spent,
  case when total_spent >= 2000 then 'High'
  when total_spent >= 500 then 'Medium'
  else 'Low'
  end as customer_segment
  from spend
  )
  Select customer_segment,
  count(*) as total_customers,
  round(sum(total_spent),2) as revenue,
  round(100 * sum(total_spent) / (select sum(total_spent) from spend), 2) as revenue_share_pct
  from grouped
  group by customer_segment
  order by revenue desc;
  -- INSIGHT : The top 31% of customers bring 83% of revenue.
 
-- INSIGHTS:
-- 1. The business made $24.9M in revenue and $10.5M in profit (42% margin). Monthly sales grew about 4 times between Jan 2021 and Jun 2022.
-- 2. Bikes are almost everything: about 95% of revenue and 93% of profit. Mountain-200 is the top model, and bikes also get returned the most (3.08%).
-- 3. A third of the customers (the high spenders) bring 83% of the revenue, and only 34% of customers ever buy twice. Keeping the big spenders and getting repeat orders matters most.
