"""Athena query execution with polling."""
import boto3
import time

REGION = "ap-northeast-1"
DATABASE = "genomics"
CATALOG = "s3tablescatalog"
WORKGROUP = "tommo-poc"

athena = boto3.client("athena", region_name=REGION)


def execute_query(sql, timeout_seconds=25):
    start = time.time()

    resp = athena.start_query_execution(
        QueryString=sql,
        QueryExecutionContext={
            "Database": DATABASE,
            "Catalog": CATALOG,
        },
        WorkGroup=WORKGROUP,
    )

    query_id = resp["QueryExecutionId"]

    while True:
        status = athena.get_query_execution(QueryExecutionId=query_id)
        state = status["QueryExecution"]["Status"]["State"]

        if state == "SUCCEEDED":
            break
        elif state in ("FAILED", "CANCELLED"):
            reason = status["QueryExecution"]["Status"].get(
                "StateChangeReason", "Unknown"
            )
            raise Exception(f"Query {state}: {reason}")

        if time.time() - start > timeout_seconds:
            athena.stop_query_execution(QueryExecutionId=query_id)
            raise Exception("Query timeout")

        time.sleep(0.5)

    results = athena.get_query_results(QueryExecutionId=query_id)
    elapsed_ms = int((time.time() - start) * 1000)

    return parse_results(results), elapsed_ms


def parse_results(results):
    """Convert Athena results to list of dicts."""
    columns = [
        col["Label"] or col["Name"]
        for col in results["ResultSet"]["ResultSetMetadata"]["ColumnInfo"]
    ]
    rows = []
    for row in results["ResultSet"]["Rows"][1:]:  # skip header
        values = [field.get("VarCharValue", "") for field in row["Data"]]
        rows.append(dict(zip(columns, values)))
    return rows
