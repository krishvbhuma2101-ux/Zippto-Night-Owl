
from pathlib import Path
import duckdb
import math

# Connect to the existing database
db_path = Path("database/zippto.duckdb")
con = duckdb.connect(str(db_path))

# Read SQL file
sql_file = Path("sql/05_experiment_analysis.sql")
sql = sql_file.read_text(encoding="utf-8")

# Execute each query separately
statements = [
    statement.strip()
    for statement in sql.split(";")
    if statement.strip()
]

for i, statement in enumerate(statements, start=1):

    print("\n" + "=" * 60)
    print(f"QUERY {i}")
    print("=" * 60)

    result = con.execute(statement).df()
    print(result.to_string(index=False))

    # Calculate p-values for Query 6
    if i == 6:

        orders_z = float(result["orders_z_score"].iloc[0])
        conversion_z = float(result["conversion_z_score"].iloc[0])

        orders_p = math.erfc(abs(orders_z) / math.sqrt(2))
        conversion_p = math.erfc(abs(conversion_z) / math.sqrt(2))

        print("\nSTATISTICAL SIGNIFICANCE")
        print("-" * 40)

        print(f"Orders p-value: {orders_p:.12g}")
        print(f"Conversion p-value: {conversion_p:.12g}")

        print(
            "Orders result:",
            "Statistically significant"
            if orders_p < 0.05
            else "Not statistically significant"
        )

        print(
            "Conversion result:",
            "Statistically significant"
            if conversion_p < 0.05
            else "Not statistically significant"
        )

con.close()
