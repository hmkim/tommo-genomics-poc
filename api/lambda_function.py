"""ToMMO PoC Genomics API — Lambda handler with routing."""
import json
import re

from athena_client import execute_query
from queries import (
    VARIANT_LOOKUP_SQL,
    VARIANT_SEARCH_SQL,
    POPULATION_AF_SQL,
    build_phenotype_af_sql,
)

VALID_CHROMS = {str(i) for i in range(1, 23)} | {"X", "Y"}


def lambda_handler(event, context):
    path = event.get("path", "")
    query_params = event.get("queryStringParameters") or {}

    if path == "/health":
        return response(200, {"status": "healthy"})

    if re.match(r"^/variants/[^/]+/\d+$", path):
        return handle_variant_lookup(path, query_params)
    elif re.match(r"^/variants/[^/]+$", path):
        return handle_variant_search(path, query_params)
    elif re.match(r"^/af/population/[^/]+/\d+$", path):
        return handle_population_af(path, query_params)
    elif re.match(r"^/af/phenotype/[^/]+/\d+$", path):
        return handle_phenotype_af(path, query_params)

    return response(404, {"error": "Not found", "path": path})


# --- Input validation ---

def validate_chrom(chrom):
    if chrom not in VALID_CHROMS:
        raise ValueError(f"Invalid chromosome: {chrom}")
    return chrom


def validate_pos(pos_str):
    pos = int(pos_str)
    if pos < 1 or pos > 300_000_000:
        raise ValueError(f"Invalid position: {pos}")
    return pos


def validate_float(value, name, min_val=None, max_val=None):
    v = float(value)
    if min_val is not None and v < min_val:
        raise ValueError(f"{name} must be >= {min_val}")
    if max_val is not None and v > max_val:
        raise ValueError(f"{name} must be <= {max_val}")
    return v


def validate_int(value, name, min_val=1, max_val=10000):
    v = int(value)
    if v < min_val or v > max_val:
        raise ValueError(f"{name} must be between {min_val} and {max_val}")
    return v


def parse_chrom_pos(path):
    """Extract and validate chrom/pos from path like /xxx/{chrom}/{pos}."""
    parts = path.strip("/").split("/")
    chrom = validate_chrom(parts[-2])
    pos = validate_pos(parts[-1])
    return chrom, pos


def parse_chrom(path):
    """Extract and validate chrom from path like /variants/{chrom}."""
    parts = path.strip("/").split("/")
    return validate_chrom(parts[-1])


# --- Handlers ---

def handle_variant_lookup(path, query_params):
    try:
        chrom, pos = parse_chrom_pos(path)
        sql = VARIANT_LOOKUP_SQL.format(chrom=chrom, pos=pos)
        rows, elapsed_ms = execute_query(sql)
        return response(200, {
            "status": "success",
            "query_time_ms": elapsed_ms,
            "count": len(rows),
            "data": rows,
        })
    except ValueError as e:
        return response(400, {"error": str(e)})
    except Exception as e:
        return response(500, {"error": str(e)})


def handle_variant_search(path, query_params):
    try:
        chrom = parse_chrom(path)
        af_min = validate_float(query_params.get("af_min", "0"), "af_min", 0, 1)
        af_max = validate_float(query_params.get("af_max", "1"), "af_max", 0, 1)
        limit = validate_int(query_params.get("limit", "100"), "limit", 1, 10000)
        sql = VARIANT_SEARCH_SQL.format(
            chrom=chrom, af_min=af_min, af_max=af_max, limit=limit
        )
        rows, elapsed_ms = execute_query(sql)
        return response(200, {
            "status": "success",
            "query_time_ms": elapsed_ms,
            "count": len(rows),
            "data": rows,
        })
    except ValueError as e:
        return response(400, {"error": str(e)})
    except Exception as e:
        return response(500, {"error": str(e)})


def handle_population_af(path, query_params):
    try:
        chrom, pos = parse_chrom_pos(path)
        sql = POPULATION_AF_SQL.format(chrom=chrom, pos=pos)
        rows, elapsed_ms = execute_query(sql)
        return response(200, {
            "status": "success",
            "query_time_ms": elapsed_ms,
            "chrom": chrom,
            "pos": pos,
            "populations": rows,
        })
    except ValueError as e:
        return response(400, {"error": str(e)})
    except Exception as e:
        return response(500, {"error": str(e)})


def handle_phenotype_af(path, query_params):
    """Phenotype-stratified AF with optional custom criteria.

    Query params for case group definition:
      diabetes=true       — diabetes patients
      hba1c_min=8.6       — HbA1c >= 8.6
      hba1c_max=5.5       — HbA1c <= 5.5
      bmi_min=30           — BMI >= 30
      bmi_max=25           — BMI <= 25
      age_min=60           — age >= 60
      age_max=40           — age <= 40

    Multiple params are combined with AND.
    No params defaults to diabetes=true (backward compatible).
    """
    try:
        chrom, pos = parse_chrom_pos(path)

        # Build phenotype condition from query params
        conditions = []
        label_parts = []

        if "diabetes" in query_params:
            val = query_params["diabetes"].lower()
            if val not in ("true", "false"):
                raise ValueError("diabetes must be 'true' or 'false'")
            conditions.append(f"p.diabetes = {val}")
            label_parts.append(f"diabetes={val}")

        for col in ("hba1c", "bmi", "age"):
            min_key = f"{col}_min"
            max_key = f"{col}_max"
            if min_key in query_params:
                v = validate_float(query_params[min_key], min_key, 0, 999)
                conditions.append(f"p.{col} >= {v}")
                label_parts.append(f"{col}>={v}")
            if max_key in query_params:
                v = validate_float(query_params[max_key], max_key, 0, 999)
                conditions.append(f"p.{col} <= {v}")
                label_parts.append(f"{col}<={v}")

        # Default: diabetes=true (backward compatible)
        if not conditions:
            conditions.append("p.diabetes = true")
            label_parts.append("diabetes=true")

        case_label = "Case(" + ", ".join(label_parts) + ")"
        sql = build_phenotype_af_sql(chrom, pos, conditions, case_label)
        rows, elapsed_ms = execute_query(sql)

        return response(200, {
            "status": "success",
            "query_time_ms": elapsed_ms,
            "chrom": chrom,
            "pos": pos,
            "criteria": " AND ".join(label_parts),
            "groups": rows,
        })
    except ValueError as e:
        return response(400, {"error": str(e)})
    except Exception as e:
        return response(500, {"error": str(e)})


# --- Response helper ---

def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
        },
        "body": json.dumps(body),
    }
