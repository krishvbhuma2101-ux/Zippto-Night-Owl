# M7 — AI Judgment

## 1. Where AI helped

AI was used as an assistant throughout the project, particularly for:

- **SQL development:** Helping draft and refine DuckDB queries for data profiling, cleaning, business questions, contribution margin and experiment analysis.
- **Debugging:** Explaining SQL errors, Python execution issues and problems encountered while connecting DuckDB to Power BI.
- **Statistical analysis:** Explaining experiment design, randomization checks, statistical significance, confidence intervals and treatment-effect changes over time.
- **Business interpretation:** Helping translate analytical results into business findings and recommendations for the CFO memo.
- **Dashboard development:** Assisting with the selection and interpretation of Power BI visuals and measures.

## 2. How AI-generated work was checked

AI-generated suggestions were not treated as automatically correct.

Validation methods included:

- Checking raw table schemas and data types before relying on SQL queries.
- Running queries in DuckDB and examining their actual outputs.
- Reconciling cleaning counts, including duplicate rows removed, test orders excluded and final cleaned order counts.
- Comparing business metrics against independently executed SQL queries.
- Checking experiment calculations using Python, including p-values and confidence intervals.
- Verifying dashboard figures against the underlying SQL views.
- Reviewing business recommendations against the calculated contribution economics and documented assumptions.

## 3. One place where AI was wrong

During SQL development, an AI-generated query referenced a `net_gmv` column in a table where that column did not exist.

DuckDB returned a Binder Error indicating that the referenced column could not be found.

Instead of assuming the query was correct, the table schema and existing views were checked. The query was then corrected to use the appropriate cleaned financial data, where `net_gmv` had been calculated.

This demonstrated that AI-generated SQL can make incorrect assumptions about the database structure and must be validated against the actual schema and query results.

## 4. Conclusion

AI accelerated development and helped explain technical and analytical concepts. However, the final decisions were based on executed queries, verified calculations and an understanding of the underlying business definitions.

AI was used as an assistant, not as a substitute for data validation or analytical judgment.