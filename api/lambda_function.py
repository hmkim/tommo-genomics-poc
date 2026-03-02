"""AWS Lambda handler for the ToMMO genomics REST API."""

import json
import traceback
from athena_client import execute_query
from queries import VARIANT_LOOKUP, VARIANT_SEARCH, POPULATION_AF, PHENOTYPE_AF

VALID_CHROMS = {str(i) for i in range(1, 23)} | {"X", "Y"}


def lambda_handler(event, context):
    """Route API Gateway proxy events to the appropriate handler."""
    path = event.get("path", "")
    method = event.get("httpMethod", "GET")
    params = event.get("queryStringParameters") or {}

    try:
        if path == "/health":
            return _response(200, {"status": "ok", "service": "tommo-poc-genomics-api"})

        # /variants/{chrom}/{pos}
        if path.startswith("/variants/"):
            return _handle_variants(path, params)

        # /af/population/{chrom}/{pos}
        if path.startswith("/af/population/"):
            return _handle_population_af(path)

        # /af/phenotype/{chrom}/{pos}
        if path.startswith("/af/phenotype/"):
            return _handle_phenotype_af(path)

        return _response(404, {"error": f"Not found: {method} {path}"})

    except ValueError as e:
        return _response(400, {"error": str(e)})
    except RuntimeError as e:
        return _response(502, {"error": str(e)})
    except Exception as e:
        traceback.print_exc()
        return _response(500, {"error": "Internal server error"})


def _handle_variants(path, params):
    """Handle /variants/{chrom} and /variants/{chrom}/{pos}."""
    parts = path.strip("/").split("/")  # ["variants", chrom] or ["variants", chrom, pos]

    if len(parts) < 2:
        raise ValueError("Missing chromosome in path")

    chrom = _validate_chrom(parts[1])

    # Single variant lookup: /variants/{chrom}/{pos}
    if len(parts) == 3:
        pos = _validate_pos(parts[2])
        sql = VARIANT_LOOKUP.format(chrom=chrom, pos=pos)
        rows, elapsed = execute_query(sql)
        return _response(200, {
            "status": "success",
            "query_time_ms": elapsed,
            "count": len(rows),
            "data": rows,
        })

    # Search by AF range: /variants/{chrom}?af_min=&af_max=&limit=
    af_min = float(params.get("af_min", "0"))
    af_max = float(params.get("af_max", "1"))
    limit = int(params.get("limit", "100"))
    if limit < 1 or limit > 1000:
        raise ValueError("limit must be between 1 and 1000")
    if af_min < 0 or af_max > 1 or af_min > af_max:
        raise ValueError("af_min/af_max must satisfy 0 <= af_min <= af_max <= 1")

    sql = VARIANT_SEARCH.format(chrom=chrom, af_min=af_min, af_max=af_max, limit=limit)
    rows, elapsed = execute_query(sql)
    return _response(200, {
        "status": "success",
        "query_time_ms": elapsed,
        "count": len(rows),
        "chrom": chrom,
        "af_range": [af_min, af_max],
        "data": rows,
    })


def _handle_population_af(path):
    """Handle /af/population/{chrom}/{pos}."""
    parts = path.strip("/").split("/")  # ["af", "population", chrom, pos]
    if len(parts) != 4:
        raise ValueError("Expected /af/population/{chrom}/{pos}")

    chrom = _validate_chrom(parts[2])
    pos = _validate_pos(parts[3])
    sql = POPULATION_AF.format(chrom=chrom, pos=pos)
    rows, elapsed = execute_query(sql)
    return _response(200, {
        "status": "success",
        "query_time_ms": elapsed,
        "chrom": chrom,
        "pos": pos,
        "populations": rows,
    })


def _handle_phenotype_af(path):
    """Handle /af/phenotype/{chrom}/{pos}."""
    parts = path.strip("/").split("/")  # ["af", "phenotype", chrom, pos]
    if len(parts) != 4:
        raise ValueError("Expected /af/phenotype/{chrom}/{pos}")

    chrom = _validate_chrom(parts[2])
    pos = _validate_pos(parts[3])
    sql = PHENOTYPE_AF.format(chrom=chrom, pos=pos)
    rows, elapsed = execute_query(sql)
    return _response(200, {
        "status": "success",
        "query_time_ms": elapsed,
        "chrom": chrom,
        "pos": pos,
        "cohorts": rows,
    })


def _validate_chrom(chrom):
    """Validate and normalize chromosome identifier."""
    chrom = chrom.upper().replace("CHR", "")
    if chrom not in VALID_CHROMS:
        raise ValueError(f"Invalid chromosome: {chrom}. Must be 1-22, X, or Y")
    return chrom


def _validate_pos(pos_str):
    """Validate genomic position."""
    try:
        pos = int(pos_str)
    except (ValueError, TypeError):
        raise ValueError(f"Invalid position: {pos_str}. Must be a positive integer")
    if pos < 1:
        raise ValueError(f"Invalid position: {pos}. Must be a positive integer")
    return pos


def _response(status_code, body):
    """Build API Gateway proxy response."""
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
        },
        "body": json.dumps(body),
    }
