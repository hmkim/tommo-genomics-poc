"""Athena query execution client for the ToMMO genomics API."""

import time
import boto3

REGION = "ap-northeast-1"
CATALOG = "s3tablescatalog"
DATABASE = "genomics"
WORKGROUP = "tommo-poc"
OUTPUT_LOCATION = "s3://tommo-poc-nrt/athena-results/"
POLL_INTERVAL_MS = 500
TIMEOUT_S = 25

_client = boto3.client("athena", region_name=REGION)


def execute_query(sql):
    """Execute an Athena query synchronously and return parsed results.

    Returns a list of dicts (one per row) with column names as keys.
    Raises RuntimeError on timeout or query failure.
    """
    response = _client.start_query_execution(
        QueryString=sql,
        QueryExecutionContext={
            "Database": DATABASE,
            "Catalog": CATALOG,
        },
        WorkGroup=WORKGROUP,
        ResultConfiguration={"OutputLocation": OUTPUT_LOCATION},
    )
    query_id = response["QueryExecutionId"]

    start = time.time()
    while True:
        status = _client.get_query_execution(QueryExecutionId=query_id)
        state = status["QueryExecution"]["Status"]["State"]

        if state == "SUCCEEDED":
            elapsed_ms = int((time.time() - start) * 1000)
            rows = _fetch_results(query_id)
            return rows, elapsed_ms

        if state in ("FAILED", "CANCELLED"):
            reason = status["QueryExecution"]["Status"].get(
                "StateChangeReason", "Unknown"
            )
            raise RuntimeError(f"Query {state}: {reason}")

        if time.time() - start > TIMEOUT_S:
            try:
                _client.stop_query_execution(QueryExecutionId=query_id)
            except Exception:
                pass
            raise RuntimeError(f"Query timed out after {TIMEOUT_S}s")

        time.sleep(POLL_INTERVAL_MS / 1000)


def _fetch_results(query_id):
    """Fetch all result rows from a completed Athena query."""
    rows = []
    paginator = _client.get_paginator("get_query_results")
    pages = paginator.paginate(QueryExecutionId=query_id)

    columns = None
    for page in pages:
        result_set = page["ResultSet"]
        if columns is None:
            columns = [
                col["Name"] for col in result_set["ResultSetMetadata"]["ColumnInfo"]
            ]
            # First page includes header row — skip it
            data_rows = result_set["Rows"][1:]
        else:
            data_rows = result_set["Rows"]

        for row in data_rows:
            values = [datum.get("VarCharValue") for datum in row["Data"]]
            rows.append(dict(zip(columns, values)))

    return rows
