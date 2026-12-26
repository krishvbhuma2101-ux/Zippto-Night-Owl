from pathlib import Path
import duckdb

# Locate project files
BASE_DIR = Path(__file__).resolve().parent

DB_PATH = BASE_DIR / "database" / "zippto.duckdb"
SQL_PATH = BASE_DIR / "sql" / "03_clean_data.sql"

# Connect to the existing database
con = duckdb.connect(str(DB_PATH))

# Read and execute SQL statements
sql = SQL_PATH.read_text(encoding="utf-8")

for statement in sql.split(";"):
    if statement.strip():
        con.execute(statement)

print("\nCleaning completed successfully!")

# Validate created tables
tables = [
    "cleaned_orders",
    "cleaned_refunds",
    "cleaned_order_financials"
]

for table in tables:
    count = con.execute(
        f"SELECT COUNT(*) FROM {table}"
    ).fetchone()[0]

    print(f"{table}: {count:,} rows")

print("\nCleaned cities:")
print(
    con.execute("""
        SELECT city, COUNT(*) AS orders
        FROM cleaned_orders
        GROUP BY city
        ORDER BY orders DESC
    """).df().to_string(index=False)
)

con.close()