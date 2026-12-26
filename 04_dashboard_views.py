from pathlib import Path
import duckdb

db_path = Path("database/zippto.duckdb")
con = duckdb.connect(str(db_path))

sql_file = Path("sql/06_dashboard_views.sql")
sql = sql_file.read_text(encoding="utf-8")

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

con.close()