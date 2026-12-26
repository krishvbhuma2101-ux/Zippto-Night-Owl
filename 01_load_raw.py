
from pathlib import Path
import duckdb

BASE_DIR = Path(__file__).resolve().parent
RAW_DIR = BASE_DIR / "data" / "raw"
DB_DIR = BASE_DIR / "database"

DB_DIR.mkdir(exist_ok=True)

db_path = DB_DIR / "zippto.duckdb"
con = duckdb.connect(str(db_path))

files = [
    "orders",
    "customers",
    "stores",
    "riders",
    "experiment_assignment",
    "cost_rider_by_hour"
]

for name in files:
    file_path = RAW_DIR / f"{name}.csv"

    if not file_path.exists():
        print(f"FILE NOT FOUND: {file_path}")
        continue

    # Load original CSV data without automatic type conversion
    con.execute(
        f"""
        CREATE OR REPLACE TABLE raw_{name} AS
        SELECT *
        FROM read_csv(?, header = true, all_varchar = true)
        """,
        [str(file_path)]
    )

    # Count rows and fully consume the result
    result = con.execute(
        f"SELECT COUNT(*) FROM raw_{name}"
    ).fetchall()

    count = result[0][0]

    print(f"Loaded raw_{name}: {count:,} rows")

print("\nAll CSV files processed successfully.")
print(f"Database: {db_path}")

con.close()
