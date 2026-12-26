# Telco Customer Churn Dashboard

An analysis of 7,043 telecom customers using **SQL Server** and **Power BI**. It shows who churns, when they leave, how much revenue is lost, and which customer segment to target first.

## Dashboard preview

![Overview page](screenshots/overview.png)
![Why customers leave page](screenshots/why-customers-leave.png)

## Key findings

- **26.5%** of customers churned, costing about **$139K** in monthly revenue (30.5% of the total).
- **Contract type matters most.** Month-to-month customers churn at 42.7%, against 11.3% on one-year and 2.8% on two-year contracts. Month-to-month contracts account for about 87% of revenue lost.
- **Churn happens early.** 52.9% of customers in their first six months churn, falling to 9.5% after four years.
- **One segment drives the loss.** Month-to-month, fiber optic, electronic check customers are 19% of customers but 42% of all churn (60.4% churn rate).
- **Services go with loyalty.** Customers with online security or tech support churn at about 15%, against about 42% without them. Streaming services make little difference.
- **Price is not a straight line.** Churn peaks in the $70-90 monthly bill range (37.8%).

## Recommendations

1. Offer annual-plan incentives to month-to-month fiber customers.
2. Encourage electronic check customers to switch to autopay.
3. Add an onboarding program for the first six months.
4. Review pricing and service quality for high-bill fiber customers.

## Tools and methods

- **SQL Server:** data quality checks, a cleaned view (`telco_clean`) with churn flags and tenure groups, and segment queries using aggregations, CTEs and window functions.
- **Power Query:** unpivoted the six add-on service columns for the services chart.
- **Power BI and DAX:** measures for churn rate, revenue lost and the at-risk segment, a conditional-format heatmap, and synced slicers for gender, partner, dependents and senior citizen status.

## Data

The public [IBM Telco Customer Churn dataset](https://github.com/IBM/telco-customer-churn-on-icp4d) (7,043 customers, 21 fields). Eleven rows had a blank total charge. All were brand-new customers with zero months of tenure, so the value was set to 0.

## Files

| File | Description |
|---|---|
| `Customer Churn dashboard.pbix` | The Power BI report (open in Power BI Desktop) |
| `Customer Churn dashboard.pdf` | A PDF export of the dashboard |
| `telco_churn_analysis (1).sql` | SQL cleaning view and analysis queries |
| `Telco-Customer-Churn.csv` | The source data |

## Note

These are associations in a single snapshot of customers, not proof of cause. The dataset is a public sample, so the figures are a worked example.
