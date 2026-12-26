# Zippto Night Owl | Data Analytics Project

## Project Overview

Zippto Night Owl is an end-to-end data analytics project evaluating a midnight-to-4 AM delivery initiative launched across four Indian cities.

The project investigates whether night-time delivery can become a sustainable business opportunity by analysing customer demand, operational performance, unit economics and the impact of a free-delivery experiment.

The analysis uses approximately 16 weeks of order data, including eight weeks following the night-delivery launch.

## Business Objectives

The project aims to answer five key questions:

1. How much demand does the night-delivery service generate?
2. Are night orders profitable after accounting for fulfilment and store costs?
3. How do night operations compare with daytime operations?
4. Does free delivery generate incremental customer demand?
5. Does the additional demand translate into improved contribution economics?

## Technology Stack

| Technology | Purpose |
|---|---|
| Python | Data loading, profiling and execution |
| DuckDB | Analytical database and SQL processing |
| SQL | Data cleaning, business analysis and experiment evaluation |
| Power BI | Interactive dashboard development |
| Git and GitHub | Version control and project submission |

## Project Structure

```text
Zippto-Night-Owl/
│
├── dashboard/
│   ├── Zippto_Night_Owl_Dashboard.pbix
│   └── Zippto_Night_Owl_Dashboard.pdf
│
├── data/
│   └── raw/
│       ├── orders.csv
│       ├── customers.csv
│       ├── stores.csv
│       ├── riders.csv
│       ├── experiment_assignment.csv
│       ├── cost_rider_by_hour.csv
│       ├── cost_sheet.json
│       └── questions.md
│
├── database/
│   └── zippto.duckdb
│
├── reports/
│   ├── Zippto_Night_Owl_Analysis_and_12_QA.docx
│   ├── Zippto_Night_Owl_Experiment_Analysis_Report.docx
│   ├── Zippto_Night_Owl_CFO_Memo.docx
│   └── 07_ai_judgment.md
│
├── sql/
│   ├── 01_data_profiling.sql
│   ├── 02_data_quality_checks.sql
│   ├── 03_clean_data.sql
│   ├── 04_business_questions.sql
│   ├── 05_experiment_analysis.sql
│   └── 06_dashboard_views.sql
│
├── 01_load_raw.py
├── 02_profile.py
├── 03_clean_data.py
├── 04_dashboard_views.py
├── .gitignore
└── README.md
```

## Dataset Overview

The dataset contains approximately 340,249 raw order records covering 16 weeks, beginning 3 August 2026.

Additional datasets include:

- Customer information
- Store information and night-enablement status
- Rider information
- Experiment assignments
- Hourly rider delivery costs
- Business cost assumptions

### Key Analytical Definitions

- **Night orders:** Orders placed from 00:00 to before 04:00 IST.
- **Day orders:** All orders outside the defined night window.
- **Launch date:** 28 September 2026.
- **Order population:** Cleaned, delivered, non-test orders.
- **Refunds:** Separate negative transactions linked to their original orders.

Legacy POS timestamps were converted from UTC to IST, while application timestamps were interpreted as IST.

## Data Quality and Cleaning

The raw dataset contained several real-world data quality issues.

| Issue | Treatment |
|---|---|
| Duplicate delivered orders | Deduplicated using order ID |
| Duplicate refund records | Deduplicated separately |
| City spelling variations | Standardised into four city names |
| Mixed UTC and IST timestamps | Converted into a common IST timestamp |
| Refund transactions | Linked to original orders |
| Test orders | Excluded from analytical order data |

### Cleaning Results

| Metric | Result |
|---|---:|
| Raw delivered rows | 321,328 |
| Duplicate delivered rows removed | 3,477 |
| Unique test orders excluded | 870 |
| Final cleaned delivered orders | 316,981 |
| Raw refund rows | 10,128 |
| Duplicate refund rows removed | 123 |
| Matched distinct refund identifiers | 10,005 |

## Business Analysis — Key Findings

The analysis addressed all 12 business questions provided in the assignment.

### Night vs Day Performance

| Metric | Night | Day |
|---|---:|---:|
| Orders | 29,343 | 144,383 |
| Average order value | ₹475.08 | ₹575.30 |
| On-time delivery | 80.31% | 66.58% |
| Refund rate | 2.72% | 1.81% |
| Contribution per order | −₹24.36 | ₹94.88 |

Night operations achieved a higher on-time delivery rate but had lower average order value, higher refunds and negative contribution economics.

Night operations generated an estimated total contribution of −₹7.15 lakh after ₹20.61 lakh in fixed night-store costs across 896 store-nights.

### City-Level Performance

Bengaluru generated the highest net GMV since launch, followed by Mumbai, Gurugram and Hyderabad.

However, the city-level contribution analysis showed that all four cities had negative night contribution after fixed store costs under the analysed assumptions.

## Free-Delivery Experiment

The experiment assigned 42,000 customers into two groups:

- Control: 20,902 customers
- Free delivery: 21,098 customers

### Experiment Results

| Metric | Control | Free Delivery |
|---|---:|---:|
| Night orders | 13,589 | 15,754 |
| Orders per assigned user | 0.6501 | 0.7467 |
| Night conversion | 21.18% | 21.53% |
| Night AOV | ₹474.54 | ₹475.54 |
| Contribution per assigned user | ₹38.44 | ₹25.71 |

### Key Findings

- Night-order frequency increased by 14.85%.
- The order-frequency difference was statistically significant.
- Conversion improved by 0.35 percentage points, but was not statistically significant.
- Average order value remained almost unchanged.
- Contribution per assigned user declined by approximately 33.1%.
- The estimated treatment effect weakened over the experiment period.

The static break-even delivery fee was estimated at approximately ₹17.05 per treatment order, assuming order volume remains unchanged.


## Power BI Dashboard

The Power BI report contains four interactive pages:

1. Executive Overview
2. Night Operations
3. Experiment Analysis
4. CFO Recommendations

### Dashboard Files

- [Download Interactive Power BI Dashboard (.pbix)](dashboard/Zippto_Night_Owl_Dashboard.pbix)
- [View Dashboard PDF](dashboard/Zippto_Night_Owl_Dashboard.pdf)

Note: Public Power BI embedding was unavailable due to organisation-level administrator restrictions. The PBIX file is provided for interactive exploration using Power BI Desktop.

## Project Reports

The following reports provide detailed documentation of the analysis and findings:

- [Data Analysis and 12 Business Questions](reports/Zippto_Night_Owl_Analysis_and_12_QA.docx)
- [Experiment Analysis Report](reports/Zippto_Night_Owl_Experiment_Analysis_Report.docx)
- [CFO Decision Memo](reports/Zippto_Night_Owl_CFO_Memo.docx)
- [AI Judgment and Validation](reports/07_ai_judgment.md)

## CFO Recommendation

The analysis does not support continuing blanket free night delivery in its current form.

Recommended actions include:

1. Test a partial delivery fee around the estimated break-even level.
2. Run a follow-up controlled experiment to measure price sensitivity.
3. Explore targeted incentives where incremental contribution justifies the subsidy.
4. Monitor overall night contribution after fixed store costs.

The central decision principle is to optimise incremental contribution rather than order growth alone.

## AI Usage and Judgment

AI tools were used as development assistants for SQL drafting, debugging, statistical explanations, business interpretation and dashboard development.

AI-generated outputs were checked against actual database schemas, executed SQL results, Python calculations and Power BI views.

One documented AI error involved referencing a `net_gmv` column in a table where it did not exist. DuckDB returned a Binder Error, after which the schema and cleaned financial data were checked and the query corrected.

Further details are documented in `reports/07_ai_judgment.md`.

## Project Deliverables

The repository contains:

- Data quality and cleaning SQL
- Business question analysis
- Experiment analysis
- Dashboard SQL views
- Python execution scripts
- DuckDB analytical database
- Power BI dashboard and PDF export
- Business analysis report
- Experiment analysis report
- CFO decision memo
- AI judgment documentation

## Author

Developed as an end-to-end data analytics project using Python, DuckDB, SQL and Power BI.

