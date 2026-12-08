#!/usr/bin/env python3
"""Count historical ERROR lines with and without the DB exclusion, using local OpenSearch."""
import ast
import json
import pathlib
import subprocess

tree = ast.parse(pathlib.Path("graylog/bootstrap.py").read_text())
db_errors = next(ast.literal_eval(node.value) for node in tree.body
                 if isinstance(node, ast.Assign) and any(
                     isinstance(t, ast.Name) and t.id == "DB_ERRORS" for t in node.targets))
start, end = "2026-12-08 15:26:25.000", "2026-12-08 15:27:25.000"
queries = {"original": "log_level:ERROR", "db_subset": f"log_level:ERROR AND {db_errors}",
           "after_exclusion": f"log_level:ERROR AND NOT {db_errors}"}
print(f"Baseline error-spike window (UTC): {start} .. {end}; lower inclusive, upper exclusive")
print("Source: local graylog_* indices via OpenSearch _count; no log bodies exported.")
for label, query in queries.items():
    body = {"query": {"bool": {"filter": [
        {"range": {"timestamp": {"gte": start, "lt": end}}},
        {"query_string": {"query": query}}]}}}
    raw = subprocess.check_output([
        "docker", "exec", "nobetci-opensearch-1", "curl", "-fsS",
        "-H", "Content-Type: application/json", "localhost:9200/graylog_*/_count",
        "-d", json.dumps(body)], text=True)
    result = json.loads(raw)
    assert not result["_shards"]["failed"], result
    print(f"{label}: {result['count']}; query: {query}")
print("This checks historical query counts. A new non-database ERROR burst was not injected.")
