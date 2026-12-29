# E-Commerce Customer Churn Analysis

**End-to-end customer retention analysis using Microsoft Excel, Python, statistical testing, MySQL and Power BI.**

This project analyses a two-year e-commerce order history to understand customer purchase inactivity, repeat-purchase behaviour, customer value, failed-order patterns and delivery performance. The work moves from order-level data inspection in Excel and Python to six MySQL business investigations and a three-page Power BI report.

> **Important definition:** In this project, *churn* is an inactivity proxy: a customer is labelled inactive when more than 180 days have passed since their latest **delivered** order, measured at **1 January 2024**. It is not a recorded account cancellation, a confirmed customer decision to leave, or a predictive churn model.

---

## Contents

- [Executive summary](#executive-summary)
- [Business problem](#business-problem)
- [Dataset overview](#dataset-overview)
- [Analytical workflow](#analytical-workflow)
- [Key findings and business insights](#key-findings-and-business-insights)
- [Power BI dashboard](#power-bi-dashboard)
- [KPI definitions and DAX](#kpi-definitions-and-dax)
- [Management recommendations](#management-recommendations)
- [Data quality, limitations and interpretation boundaries](#data-quality-limitations-and-interpretation-boundaries)
- [Tools and technologies](#tools-and-technologies)
- [Reproducing the analysis](#reproducing-the-analysis)
- [Repository structure](#repository-structure)
- [Publication checklist](#publication-checklist)
- [Author](#author)

---

## Executive summary

The analysis shows that the customer-retention opportunity is concentrated around three areas: converting first-time buyers into repeat customers, re-engaging valuable customers who have become inactive, and investigating failed or delayed fulfilment.

| Headline measure | Result | What it means |
|---|---:|---|
| Raw orders | 500 | Order-level records in the source workbook |
| Customers across all order statuses | 260 | Distinct customer IDs in the raw order table |
| Delivered orders | 471 | 94.2% of all raw orders |\n| Delivered revenue (historical order value) | 652,694.96 | Sum of delivered order values over the observation window |
| Customers with at least one delivered order | 253 | Population used for customer-level inactivity and RFM analysis |
| 180-day inactive customers | 151 (59.68%) | No delivered purchase in the 180 days before the 1 January 2024 snapshot |\n| Historical delivered value associated with inactive customers | 329,822.05 | Descriptive historical value, not forecast revenue loss |
| Customers active within 180 days | 102 (40.32%) | Had a delivered purchase within the defined recency window |
| One-time delivered buyers | 116 (45.85%) | Customers with exactly one delivered order |
| Gross value of cancelled / unavailable orders | 43,392.72 | Value attached to the 29 failed orders; not an accounting-verified revenue loss |\n| Average delivery time | 16.68 days | Mean delivery time across delivered orders |\n| Average review score | 3.76 / 5 | Mean review score across delivered orders |
| High-value dormant RFM segment | 71 customers | 35.0% of observed delivered customer value in the SQL RFM output |

The workbook does not contain a currency-code field. Monetary figures in this README are therefore shown in the same source-value convention used by the workbook and report; the `$` symbol in dashboard formatting should not be treated as a verified currency designation.

## Business problem

An e-commerce business needs more than order totals to understand whether customers return, where purchase activity slows, and which operational issues may be affecting the customer experience. A customer may complete an initial purchase but never return; another may have generated substantial historical value but may not have purchased recently. Failed orders can also prevent a customer from receiving their first successful delivery.

This project investigates the following business questions:

1. What proportion of customers with a delivered order have become inactive under a 180-day recency definition?
2. How does inactivity differ between one-time buyers and repeat buyers?
3. Which RFM segments combine high historical delivered value with long purchase recency?
4. How much order value is associated with cancelled and unavailable orders, and how does it vary by payment method?
5. How long do customers typically wait between successive delivered purchases?
6. Does the first delivered product category show different one-time-buyer and inactivity patterns?
7. How does exact-month customer activity vary across acquisition cohorts?
8. Where do delivery time and freight-to-price ratios differ across state codes?
9. How did delivered order volume, delivered value and average order value change between 2022 and 2023?

The analysis is descriptive and diagnostic. It identifies patterns that management can investigate; it does not establish causal churn drivers or estimate the incremental impact of retention campaigns.

## Dataset overview

The source file is an Excel workbook with four worksheets. The raw order table contains 500 records and 16 fields, covering 1 January 2022 to 30 December 2023.

| Worksheet | Contents | Records / dimensions |
|---|---|---:|
| `Raw_Orders` | Order-level transactions and fulfilment information | 500 rows × 16 columns |
| `RFM_Segments` | Earlier customer-level RFM scoring output | 253 customer records |
| `Cohort_Data` | Cohort-month and order-month activity counts | 173 cohort-month rows |
| `Category_Summary` | Category-level order, value, review, delivery and churn summary | 8 product categories |

### Raw order fields

The 16 raw fields cover:

| Business area | Fields |
|---|---|
| Identifiers | `order_id`, `customer_id` |
| Dates and cohorts | `order_purchase_date`, `order_month`, `order_quarter`, `cohort_month` |
| Product and order value | `product_category`, `price`, `order_quantity`, `total_order_value` |
| Payment and geography | `payment_type`, `customer_state` |
| Fulfilment and experience | `freight_value`, `review_score`, `delivery_days`, `order_status` |

### Customer population and analytical grain

The raw table has 260 distinct customers across all order statuses. The customer master used for churn and RFM analysis is built from **delivered orders**, so it contains 253 customers. Seven customers in the raw history have no delivered order recorded in the observation window; they are not included in the 253-customer 180-day inactivity denominator.

The recorded data-quality review reports no missing fields in `Raw_Orders` and no duplicate `order_id` values. The notebook also checks the order-value formula with an assertion before splitting delivered and failed orders.

The analysis uses different grains deliberately:

- **Order grain:** 500 raw orders, including delivered, cancelled and unavailable orders.
- **Delivered-order grain:** 471 successfully delivered orders, used for purchase behaviour and delivery analysis.
- **Delivered-customer grain:** 253 customers with at least one delivered order, used for inactivity and customer segmentation.

Do not compare order counts and customer counts as though they were the same measure.

## Analytical workflow

### 1. Excel — data foundation and initial inspection

The workbook provides the raw order table and supporting RFM, cohort and category summary worksheets. These sheets were inspected as the starting point for the analysis. The supporting RFM worksheet represents an earlier additive scoring version; the later SQL `NTILE(4)` RFM segmentation is used for the main segment findings in this README.

### 2. Python — data cleaning and preparation

The notebook uses **Pandas**, **NumPy** and **SciPy**. Its recorded workflow includes:

- Loading all four workbook sheets and reviewing sample records.
- Removing leading and trailing whitespace from string columns.
- Converting `order_purchase_date` to a datetime type.
- Checking the order-value calculation with an assertion:
  `total_order_value = (price + freight_value) × order_quantity`.
- Separating delivered orders from cancelled and unavailable orders using a Boolean mask.
- Rebuilding each delivered customer's cohort month from their earliest delivered purchase date, rather than relying on the original cohort field where it had drifted.

### 3. Python — feature engineering and customer-level analysis

The notebook constructs a customer master from delivered orders and derives:

| Feature | Definition in this project | Why it is useful |
|---|---|---|
| `frequency` | Count of delivered orders per customer | Separates one-time and repeat buyers |
| `monetary` | Sum of delivered order value per customer | Measures observed historical delivered value |
| `avg_order_value` | Mean delivered order value per customer | Describes average historical order value at customer level |
| `recency_days` | Days from the customer's latest delivered order to 1 January 2024 | Supports the 180-day inactivity label |
| `tenure_days` | Days between the first and latest delivered purchase in the observed data | Describes the observed purchase span; it is not account-registration tenure |
| `primary_category` | Most frequently purchased delivered category; ties are resolved alphabetically | Provides a customer-level category descriptor |
| `true_cohort_month` | Month of the customer's earliest delivered purchase | Supports cohort analysis |
| `freight_ratio` | `freight_value / price` at order level | Compares freight cost with product price |
| `delivery_sla_status` | Fast (≤10 days), Standard (11–20 days), or Slow (>20 days) | Groups delivered orders by delivery time |
| `is_churned` | 1 when `recency_days > 180`, otherwise 0 | Implements the project's 180-day inactivity proxy |

The notebook creates the customer master using delivered orders only. Its 180-day classification is anchored to the fixed snapshot date of 1 January 2024, not to the current date.

### 4. Python — statistical hypothesis testing

Two statistical tests are recorded in the notebook. The hypotheses and interpretations below reflect the test directions implemented in the notebook.

| Business question | Test and comparison | Reported result | Interpretation |
|---|---|---:|---|
| Is one-time purchasing associated with 180-day inactivity? | Chi-square test of independence on a customer-level table: `frequency == 1` versus `is_churned` | **p = 0.0038** | Evidence of an association in this sample; this does not show that one-time purchasing causes inactivity. |
| Do faster deliveries have higher review scores? | One-sided Mann–Whitney U test comparing order reviews for delivery ≤15 days versus >15 days; alternative is that the faster group has higher scores | **p = 0.6244** | The test did not find statistically significant evidence for the specified alternative. |

#### One-time versus repeat buyers

| Customer group | Customers | Inactive customers | 180-day inactivity rate |
|---|---:|---:|---:|
| One-time buyers | 116 | 81 | 69.83% |
| Repeat buyers | 137 | 70 | 51.09% |

The difference is approximately **18.74 percentage points**. The chi-square result supports a statistical association between purchase frequency group and inactivity in this dataset. It does not establish causation or guarantee that a second purchase prevents future inactivity.

#### Statistical interpretation limits

- The Mann–Whitney test is run at order level. A customer can contribute more than one delivered order, so observations may not be independent. The notebook does not model customer-level clustering; interpret this p-value cautiously.
- The Mann–Whitney comparison uses a ≤15-day split, while the dashboard's SLA visuals use ≤10, 11–20 and >20 day categories. These are different group definitions.
- The notebook reports p-values but does not provide a full assumption audit, confidence intervals or effect-size analysis.
- Statistical significance is not the same as commercial importance. The findings should be validated with larger data and controlled retention tests before operational decisions are made.

### 5. MySQL — six business investigations

The notebook exports three tables to MySQL:

- `raw_orders`
- `clean_delivered_orders`
- `clean_customer_master`

The SQL script creates six analytical views. It uses CTEs, aggregations, `CASE`, `ROW_NUMBER()`, `LAG()`, `FIRST_VALUE()`, `NTILE(4)`, `RANK()`, date functions and window functions.

| SQL view | Business question | Main analytical output |
|---|---|---|
| `vw_revenue_leakage` | Which payment methods and order statuses account for failed-order value, and how many first attempts have no later delivered order recorded? | Failed-order count and gross order value by payment method and status |
| `vw_behavioral_rfm` | Which customers are recent, frequent and high-value, and which valuable customers have become dormant? | Five actionable RFM groups with customer counts, average recency and observed value share |
| `vw_interpurchase_gaps` | How long do customers take to move from one delivered purchase to the next? | Transition counts, average / minimum / maximum days between orders and average repeat-order value |
| `vw_category_gateway_churn` | How does inactivity differ by a customer's first delivered product category? | Customer counts, first-delivery experience, one-time-buyer share, 180-day inactivity and average historical delivered value |
| `vw_cohort_retention_matrix` | What share of each acquisition cohort is active in Months 1, 2, 3 and 6? | Monthly cohort activity matrix |
| `vw_regional_logistics` | Which state codes combine higher delivery times or freight-to-price ratios with different order value and repeat activity? | State-level delivery, freight ratio, customer, order and value metrics |

### 6. Power BI — interactive reporting

The PBIX contains three report pages. The report brings together churn health, revenue leakage, RFM value, cohort activity, repeat-purchase timing, category patterns and regional fulfilment measures.

## Key findings and business insights

### Finding 1 — 180-day inactivity affects 59.68% of the delivered-customer base

- **Evidence:** 151 of 253 customers with at least one delivered order had more than 180 days since their latest delivered purchase at the 1 January 2024 snapshot. The remaining 102 customers (40.32%) were within the 180-day window.
- **Interpretation:** A substantial share of the observed delivered-customer base had no recent purchase by the snapshot date.
- **Business implication:** Management should distinguish customers who have recently purchased from customers whose purchase recency has crossed the inactivity threshold.
- **Action to test:** Establish a consistent inactivity monitoring process and test targeted reactivation campaigns. Measure reactivation and subsequent delivered value against a holdout group.

### Finding 2 — the first-to-second purchase transition is a clear retention opportunity

- **Evidence:** 116 customers (45.85%) made exactly one delivered purchase. Their inactivity rate was 69.83%, compared with 51.09% among 137 repeat buyers. The chi-square test reported p = 0.0038.
- **Interpretation:** One-time purchasing and 180-day inactivity are associated in this customer sample.
- **Business implication:** A large group did not progress beyond the first delivered purchase, making the post-delivery period an important part of the customer journey.
- **Action to test:** Test post-delivery follow-ups, relevant recommendations and reminders that encourage a second purchase. Track second-order conversion, one-time-buyer share and 180-day inactivity.

### Finding 3 — a dormant high-value customer group represents 35% of observed delivered value

The main SQL/dashboard RFM version uses quartile-based `NTILE(4)` scores across recency, frequency and monetary value.

| SQL RFM segment | Customers | Customer share | Average recency | Share of observed delivered value |
|---|---:|---:|---:|---:|
| Champions | 63 | 24.9% | 101 days | 44.2% |
| Can't Lose Them (High-Value Dormant) | 71 | 28.1% | 407 days | 35.0% |
| Loyal & Active | 63 | 24.9% | 115 days | 12.7% |
| Hibernating / Lost | 35 | 13.8% | 572 days | 5.5% |
| At Risk | 21 | 8.3% | 333 days | 2.6% |

- **Interpretation:** The 71-customer Can't Lose Them group combines long recency with relatively high historical frequency and/or monetary value. It represents a potential reactivation pool.
- **Business implication:** Retention effort can be prioritised by both inactivity and historical customer value, rather than treating all inactive customers identically.
- **Action to test:** Run a personalised win-back experiment for this segment and compare incremental reactivation and post-reactivation value with a holdout group.

> **RFM version control:** The workbook's `RFM_Segments` worksheet uses an earlier additive scoring approach, and an older notebook markdown note also contains earlier Champion figures. The SQL `NTILE(4)` results above are the version used for the final RFM story. Do not mix the two sets of counts or percentages.

### Finding 4 — 29 failed orders carry 43,392.72 in gross order value

| Failed status | Orders | Gross order value |
|---|---:|---:|
| Cancelled | 15 | 24,232.50 |
| Unavailable | 14 | 19,160.22 |
| **Total** | **29** | **43,392.72** |

The 29 failed orders represent 5.8% of the 500 raw orders. The SQL output shows:

- Debit card: approximately 14,432.88 combined gross value across cancelled and unavailable orders, the largest payment-method total.
- Voucher: 6 of the 15 cancelled orders (40%).
- Credit-card unavailable orders: 7,580.63 in gross order value.
- Seven customers had a failed first recorded order and no later delivered order recorded in the observation window.

- **Interpretation:** Failed fulfilment is a separate operational issue from inactivity among customers who have received a delivered order.
- **Business implication:** Payment-method and stock-availability problems may interrupt the journey before a first successful delivery.
- **Action to test:** Investigate cancellation and unavailable-order reasons by payment method and product. Track failed-order rate, gross failed-order value and first-order delivery completion.

The failed-order amount is the sum of order values attached to cancelled / unavailable records. It is not proof that the business recognised an equivalent accounting loss. “No later delivered order recorded” is used instead of “permanently lost”, because customers may purchase outside the observed period.

### Finding 5 — the first repeat delivered order takes an average of 201.7 days

| Purchase transition | Transitions | Average gap (days) | Minimum gap (days) | Maximum gap (days) | Average value of next order |
|---|---:|---:|---:|---:|---:|
| Order 1 → Order 2 | 137 | 201.7 | 2 | 657 | 1,332.41 |
| Order 2 → Order 3 | 56 | 135.3 | 1 | 562 | 1,280.25 |
| Order 3 → Order 4 | 13 | 93.2 | 6 | 211 | 1,516.72 |
| Order 4 → Order 5 | 4 | 151.3 | 53 | 371 | 864.13 |

- **Interpretation:** The first-to-second delivered purchase interval is the longest average transition in the output.
- **Business implication:** The first repeat-purchase journey deserves specific attention. However, the observed average is not a universal or optimal reminder date.
- **Action to test:** Use customer-level purchase history and category context to test reminder timing rather than sending every customer the same message after a fixed number of days.

Later transitions have small samples (13 and 4 transitions), so their averages are less stable.

### Finding 6 — inactivity varies by first delivered product category

The category is the customer's **first delivered category**, not necessarily the first category they attempted to purchase.

| First delivered category | Customers | One-time-buyer share | 180-day inactivity rate |
|---|---:|---:|---:|
| Books | 28 | 46.4% | 67.9% |
| Food & Beverage | 23 | 52.2% | 65.2% |
| Sports | 23 | 39.1% | 60.9% |
| Home & Garden | 38 | 39.5% | 60.5% |
| Electronics | 50 | 58.0% | 60.0% |
| Toys | 17 | 23.5% | 58.8% |
| Clothing | 37 | 45.9% | 56.8% |
| Beauty | 37 | 45.9% | 51.4% |

- **Interpretation:** Books has the highest observed inactivity rate in this SQL comparison (67.9%); Beauty has the lowest (51.4%). Electronics has the largest one-time-buyer share (58.0%).
- **Business implication:** First delivered category may help frame retention analysis, but category differences do not prove that a product category causes inactivity.
- **Action to test:** Review first-to-second purchase conversion by category and test relevant cross-sell or follow-up journeys. Interpret the percentages in light of the modest category sample sizes.

> The workbook's `Category_Summary` sheet contains a different `churn_rate_%` series. Its figures do not match the SQL 180-day inactivity calculation above. The two series are not treated as interchangeable in this README; use the documented SQL definition for the category findings.

### Finding 7 — exact-month cohort activity is low and uneven

The executive review reports weighted exact-month activity using only cohorts that had enough time to reach the relevant month.

| Observation month | Active customers | Eligible cohort customers | Exact-month activity rate |
|---|---:|---:|---:|
| Month 1 | 19 | 245 | 7.76% |
| Month 2 | 9 | 237 | 3.80% |
| Month 3 | 15 | 231 | 6.49% |
| Month 6 | 16 | 206 | 7.77% |

These are **exact-month activity rates**, not cumulative retention or survival rates. A customer can be inactive in one month and return in a later month, so the percentages need not decline monotonically. The original SQL matrix writes zero when a cohort-month has no record; a future or not-yet-observable month should be blank, not interpreted as 0% retention. The denominator also changes as only mature cohorts are eligible.

### Finding 8 — one in three delivered orders took more than 20 days

| Delivery tier | Delivered orders | Share |
|---|---:|---:|
| Fast (≤10 days) | 117 | 24.8% |
| Standard (11–20 days) | 197 | 41.8% |
| Slow (>20 days) | 157 | 33.3% |

Average delivery time was 16.68 days and average review score was 3.76 / 5. The overall average review score was 3.76 / 5. The Mann–Whitney test used a different ≤15 versus >15 day split and reported p = 0.6244 for the one-sided faster-group-higher alternative. The available test did not establish a statistically significant review-score difference.

- **Business implication:** Long delivery times are a visible service-level issue to monitor, but this analysis does not prove they caused lower review scores or customer inactivity.
- **Action to test:** Investigate slow-delivery lanes and products, then monitor delivery SLA breach rate, review scores and repeat-purchase behaviour over time.

### Finding 9 — regional delivery and freight burden vary by state code

The SQL regional view reports state-level delivered value, average delivery days and average freight-to-price ratio.

| State code | Delivered value | Average delivery days | Freight-to-price ratio |
|---|---:|---:|---:|
| PR | 92,358.88 | 15.3 | 11.8% |
| PE | 79,198.79 | 15.7 | 13.1% |
| GO | 74,487.31 | 17.1 | 11.8% |
| SC | 71,756.57 | 15.8 | 13.8% |
| BA | 67,747.76 | 16.4 | 13.7% |
| RJ | 55,891.19 | 18.0 | 13.3% |
| SP | 53,292.69 | 18.2 | 11.9% |
| CE | 53,271.99 | 16.6 | 13.1% |
| MG | 53,197.27 | 18.2 | 11.9% |
| RS | 51,492.51 | 16.8 | 12.4% |

SP and MG have the longest average delivery time in the listed output (18.2 days), while SC has the highest average freight-to-price ratio (13.8%). PR has the highest delivered value among the listed state codes.

Freight-to-price is a relative freight burden measure, not profit margin or margin erosion. State codes are not mapped to full names in the source workbook, so map and validate them before assigning regional actions.

### Finding 10 — order volume increased while delivered value and AOV declined

| Measure | 2022 | 2023 | Year-over-year change |
|---|---:|---:|---:|
| Delivered orders | 228 | 243 | +6.6% |
| Delivered value | 329.4K | 323.3K | −1.9% |
| Average order value | — | — | −7.9% |

The two-year delivered value reported by the analysis is 652,694.96. The pattern means a higher delivered order count did not translate into higher delivered value in 2023. Product mix, quantity, price and freight composition are possible areas for further investigation; the data does not identify a single cause.

## Power BI dashboard

The report contains three pages. The screenshots below should be uploaded to the repository using the paths shown.

### 1. Executive Overview — Revenue, Leakage & Churn Health

![Executive Overview](Dashboard%20Screenshots/Executive_Overview.webp.png)

**What management can see:** Delivered value, gross failed-order value, 180-day inactivity, one-time-buyer share and historical value associated with inactive customers. The page also compares failed-order value by payment method and status, customer activity status and monthly revenue / order volume.

**Business question answered:** What is the current customer inactivity picture, and where do order and fulfilment issues appear in the observed history?

### 2. RFM & Cohort Retention Deep Dive

![RFM and Cohort Retention](Dashboard%20Screenshots/RFM_and_Cohort_Retention.webp.png)

**What management can see:** Observed value and customer share by SQL RFM segment, average days between repeat orders, cohort-month activity and customer monetary value against recency.

**Business question answered:** Which customer segments may deserve reactivation attention, and how does customer activity develop after the first delivered purchase?

### 3. Product Gateway & Regional Logistics Bottlenecks

![Category and Logistics](Dashboard%20Screenshots/Category_and_Logistics.webp.png)

**What management can see:** Inactivity by first delivered category, state-level delivered value alongside average delivery days, delivery SLA mix by category, and category retention / value metrics.

**Business question answered:** Which first delivered categories and regional fulfilment areas should be investigated for retention and service improvements?

### Power BI data model

![Power BI Data Model](Dashboard%20Screenshots/PowerBI_Data_Model.webp.png)

The supplied model screenshot shows `clean_customer_master`, `clean_delivered_orders`, `raw_orders`, `Dim_Date` and the six SQL analytical views. Review relationship cardinality, filter direction and slicer interactions in Power BI Desktop. Pre-aggregated SQL views do not necessarily respond to customer, date or state filters unless their model relationships and visual interactions are designed for that behaviour.

## Project files

The repository includes the source workbook, the end-to-end notebook, the SQL investigation, the Power BI report and supporting documentation.

| Deliverable | Repository file |
|---|---|
| Source dataset and supporting worksheets | [Excel workbook](Dataset/ecommerce_churn_analysis.xlsx) |
| Python cleaning, feature engineering and statistical tests | [Jupyter notebook](Python/E-commerce_churn_analysis.ipynb) |
| SQL business investigation and six analytical views | [SQL script](SQL/e_commerce_churn_analysis.sql) |
| SQL outputs and interpretation notes | [SQL results document](SQL/E_Commerce_Customer_Churn_SQL_Query_Results.docx) |
| Interactive three-page report | [Power BI PBIX](Power%20BI/E_Commerce_Churn_analysis.pbix) |
| DAX KPI definitions and measures | [DAX documentation](Power%20BI/E_Commerce_Customer_Churn_DAX_Measures_and_KPIs.docx) |
| Executive communication deck | [Executive review presentation](Presentation/E_Commerce_Customer_Churn_Executive_Review.pptx) |

The workflow screenshots are stored in [Python/Workflow Screenshots](Python/Workflow%20Screenshots/), and the Power BI page images are stored in [Dashboard Screenshots](Dashboard%20Screenshots/).

## KPI definitions and DAX

The supplied DAX documentation covers the following measure groups:

| KPI / measure | Definition used in the report | Interpretation note |
|---|---|---|
| Churned Customers | Count of customer-master rows where `is_churned = 1` | Customer count, not a count of cancellation events |
| Customer Churn Rate % | Churned customer count divided by all rows in `clean_customer_master` | 151 / 253 under the 1 January 2024 snapshot |
| One-Time Buyer % | Customers with `frequency = 1` divided by all customer-master rows | 116 / 253 |
| Revenue at Risk (Churned) | Sum of `monetary` for customers labelled inactive | Historical delivered value associated with inactive customers, not forecast revenue loss |
| Delivered Revenue | Sum of `total_order_value` in `clean_delivered_orders` | Observed delivered value over the analysis window |
| Total Delivered Orders | Row count of `clean_delivered_orders` | Order count, not customer count |
| Average Order Value | Delivered revenue divided by delivered-order count | Order-level average, not average customer lifetime value |
| Fulfillment Rate % | Delivered order count divided by raw-order count | 471 / 500 |
| Lost Revenue (Cancelled/Unavail) | Sum of raw order value where status is cancelled or unavailable | Gross failed-order value; not independently verified accounting loss |
| Avg Delivery Days | Mean `delivery_days` in delivered orders | Order-level average |
| Avg Review Score | Mean `review_score` in delivered orders | Order-level average |
| SLA Breach Rate % (>20d) | Delivered orders with `delivery_days > 20` divided by delivered orders | 157 / 471 (33.3%) |

**DAX naming note:** The supplied measure called `Total Active Customers` is implemented as `COUNTROWS(clean_customer_master)`. It counts all customer-master rows, including customers classified as inactive. In this README, the denominator is described as the *delivered-customer base* or *total customers in the delivered customer master* to avoid implying that all 253 are currently active.

## Management recommendations

The analysis supports the following testable actions. These are proposals for evaluation, not measured outcomes from this dataset.

| Priority | Evidence | Management action to test | Success measures |
|---|---|---|---|
| 1. Improve the second-purchase journey | 45.85% are one-time buyers; their inactivity rate is 69.83% | Test post-delivery follow-ups, tailored recommendations and reminders for customers who have not made a second purchase | Second-order conversion, one-time-buyer share, 180-day inactivity |
| 2. Reactivate valuable dormant customers | 71 Can't Lose Them customers represent 35.0% of observed delivered value | Run a personalised win-back test with a holdout group | Incremental reactivation, post-reactivation delivered value, repeat rate |
| 3. Reduce failed fulfilment | 29 failed orders carry 43,392.72 in gross order value | Investigate payment-method failures, stock availability and first-order failures | Failed-order rate, gross failed-order value, first-order delivery completion |
| 4. Investigate slow delivery | 33.3% of delivered orders took more than 20 days | Review products and state-code lanes with longer delivery times | SLA breach rate, delivery days, review score, repeat-purchase rate |
| 5. Test category-specific retention | SQL inactivity ranges from 51.4% to 67.9% across first delivered categories | Review first-to-second conversion by category and test category-relevant follow-up content | Category-level second-order conversion and inactivity |
| 6. Standardise retention measurement | Cohort maturity, inactivity definitions and legacy RFM outputs differ | Lock the snapshot date, inactivity definition, RFM version and mature-cohort rules in reporting | Reconciled KPI definitions and mature-cohort activity rates |

For any campaign, use a holdout group or controlled experiment before claiming incremental churn reduction or recovered revenue.

## Data quality, limitations and interpretation boundaries

1. **Churn is a proxy.** The 180-day label measures purchase inactivity as of 1 January 2024. It does not confirm that a customer cancelled an account or will never return.
2. **The analysis is based on delivered customers.** The 253-customer inactivity denominator excludes seven customers in the raw table who have no delivered order recorded in the observation period.
3. **Historical value is not future value.** The monetary feature is the sum of observed delivered order values. It is not a predicted Customer Lifetime Value (CLV).
4. **Failed-order value is not verified lost revenue.** The 43,392.72 is the gross value attached to cancelled and unavailable records. It is not a profitability or accounting loss calculation.
5. **Currency is not defined.** The source workbook has no currency code. Confirm the currency before using currency symbols in external reporting.
6. **RFM versions differ.** The workbook's additive RFM output and the SQL `NTILE(4)` output are different scoring methods. The SQL version is used for the main RFM results in this README.
7. **Category churn measures differ.** The `Category_Summary` worksheet's `churn_rate_%` figures do not match the SQL 180-day inactivity calculation. They are not combined.
8. **Cohort outputs need maturity handling.** The original SQL query zero-fills missing cohort-month observations, including periods that may not yet be observable. The corrected exact-month activity rates use mature eligible cohorts and are not cumulative retention rates. The Power BI cohort matrix also displays a total row that sums cohort percentages; those totals are not valid overall retention rates and should not be interpreted as such.
9. **Statistical tests have limits.** The Chi-square result is an association, not causation. The Mann–Whitney comparison is order-level and may include multiple orders from the same customer.
10. **Freight ratio is not margin.** `freight_value / price` is a relative freight-to-price measure; margin requires cost and revenue definitions not provided here.
11. **State codes are unmapped.** The workbook contains two-letter codes without a supplied codebook.
12. **No predictive churn model was built.** There are no labelled future outcomes or model validation results in this project. The RFM groups are descriptive segments, not validated risk scores.
13. **Customer tenure is limited.** `tenure_days` measures the span between first and last observed delivered purchases, not time since account registration.

## Tools and technologies

- **Microsoft Excel** — source workbook, worksheet review and supporting summaries.
- **Python** — Pandas, NumPy and SciPy for data inspection, cleaning, feature engineering and statistical tests.
- **MySQL 8+** — CTEs, views, joins / aggregations, window functions and date analysis.
- **Power BI Desktop** — data model, interactive report pages, slicers and business KPIs.
- **DAX** — customer, churn, delivered revenue, fulfilment and delivery measures.
- **Jupyter Notebook** — documented Python workflow.

## Reproducing the analysis

### Python environment

The notebook uses the packages listed in the repository's `requirements.txt`:

```bash
pip install -r requirements.txt
```

1. Clone or download the repository and install the packages listed in `requirements.txt`.
2. Launch Jupyter from the repository root and open `Python/E-commerce_churn_analysis.ipynb`.
3. In the four Excel-loading statements, point the workbook to `Dataset/ecommerce_churn_analysis.xlsx`. The notebook currently uses only the workbook filename, so this relative path adjustment is needed when the notebook is run from the repository root.
4. Before running the MySQL export section, replace the hard-coded connection cell with a local environment-variable configuration. For example:

```python
import os
from urllib.parse import quote_plus
from sqlalchemy import create_engine

db_user = os.environ["MYSQL_USER"]
db_password = quote_plus(os.environ["MYSQL_PASSWORD"])
db_host = os.getenv("MYSQL_HOST", "localhost")
db_name = os.getenv("MYSQL_DATABASE", "ecommerce_churn_db")

engine = create_engine(
    f"mysql+pymysql://{db_user}:{db_password}@{db_host}:3306/{db_name}"
)
```

5. Create the `ecommerce_churn_db` database in MySQL, then run the notebook's export cells to create `raw_orders`, `clean_delivered_orders` and `clean_customer_master`.

### MySQL

Use MySQL 8 or later for the window functions used in the SQL script. After the notebook tables have been loaded, execute `SQL/e_commerce_churn_analysis.sql` to create the six analytical views and inspect their outputs.

### Power BI

Open `Power BI/E_Commerce_Churn_analysis.pbix` in Power BI Desktop. Confirm the data source connections and validate relationships, filter propagation and slicer interactions before relying on cross-page or cross-table comparisons.

## Repository structure

The structure below matches the filenames and folders currently committed to this repository.

```text
ecommerce-customer-churn-analysis-excel-python-sql-power-bi/
├── README.md
├── .gitignore
├── requirements.txt
├── Dataset/
│   └── ecommerce_churn_analysis.xlsx
├── Python/
│   ├── E-commerce_churn_analysis.ipynb
│   └── Workflow Screenshots/
│       ├── 01_Data_Loading_and_Audit.png.png
│       ├── 02_Data_Cleaning_and_Standardization.webp.png
│       ├── 03_Feature_Engineering.webp.png
│       ├── 04_Customer_Feature_Engineering.webp.png
│       ├── 05_Statistical_Hypothesis_Testing.webp.png
│       └── 06_MySQL_Export_Sanitized.webp.png
├── SQL/
│   ├── e_commerce_churn_analysis.sql
│   └── E_Commerce_Customer_Churn_SQL_Query_Results.docx
├── Power BI/
│   ├── E_Commerce_Churn_analysis.pbix
│   └── E_Commerce_Customer_Churn_DAX_Measures_and_KPIs.docx
├── Dashboard Screenshots/
│   ├── Executive_Overview.webp.png
│   ├── RFM_and_Cohort_Retention.webp.png
│   ├── Category_and_Logistics.webp.png
│   └── PowerBI_Data_Model.webp.png
└── Presentation/
    └── E_Commerce_Customer_Churn_Executive_Review.pptx
```

## Publication checklist

Before making the repository public:

- **Urgent:** The currently committed Python notebook contains a hard-coded MySQL password in its connection cell. Rotate that database password immediately, remove the literal credential from the notebook, and use environment variables or an untracked local configuration file. A `.gitignore` rule does not remove a secret from a file that is already tracked or from Git history.
- Do not publish the earlier notebook screenshot that exposed the database credential. The repository currently contains a screenshot named `06_MySQL_Export_Sanitized.webp.png`; inspect it once more in the final publication pass and retain only the sanitised version.
- Confirm that the order/customer data and customer identifiers are synthetic or cleared for public release. Customer codes alone do not establish permission to publish the underlying transaction records.
- Review the PBIX for embedded data, source paths, credentials and customer-level records before upload.
- The executive presentation contains an outdated data-model description on one slide that references tables from a different project. Correct that slide before treating the presentation as final.
- Ensure the Excel filename, notebook input path and README repository tree agree. The tree in this README reflects the current GitHub filenames, including existing spaces and file extensions.
- Keep the workbook's legacy additive RFM and category churn values clearly separated from the SQL 180-day / `NTILE(4)` results.

## Author

**Mohammed Muflih PM**  
Data Analytics Portfolio Project  
Excel | Python | MySQL | Power BI

---

*This project demonstrates an end-to-end analytical workflow: inspecting transactional data, preparing customer-level features, testing behavioural associations, investigating business questions in SQL, building an interactive Power BI report and translating observed patterns into measurable retention experiments.*