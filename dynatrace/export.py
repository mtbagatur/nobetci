"""Pull Dynatrace (Grail) data for one time window into plain files, so nothing is lost when the trial ends.

Runs every dql/*.dql with {from}/{to} filled in and writes one JSON file per query.
Needs DT_ENV_URL (https://<id>.apps.dynatrace.com) and DT_READ_TOKEN (platform token) in the environment.
The token is only sent in the Authorization header; it is never printed or written.

Usage: python3 export.py <from ISO> <to ISO> <out dir>
"""
import json, os, pathlib, sys, time, urllib.error, urllib.parse, urllib.request

QUERY = "/platform/storage/query/v1/query:execute"
POLL = "/platform/storage/query/v1/query:poll?request-token="


def call(base, token, path, body=None):
    req = urllib.request.Request(base + path, method="POST" if body is not None else "GET",
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


def run_query(base, token, dql, poll_wait=1.0, max_polls=120):
    r = call(base, token, QUERY, {"query": dql, "requestTimeoutMilliseconds": 30000, "maxResultRecords": 10000})
    for _ in range(max_polls):
        if r.get("state") == "SUCCEEDED":
            return r["result"]
        if r.get("state") not in (None, "RUNNING", "NOT_STARTED"):
            raise RuntimeError("query state " + str(r.get("state")))
        time.sleep(poll_wait)
        r = call(base, token, POLL + urllib.parse.quote(r["requestToken"]))
    raise RuntimeError("query did not finish")


def main(argv, env=os.environ):
    start, end, out = argv[1], argv[2], pathlib.Path(argv[3])
    base, token = env["DT_ENV_URL"].rstrip("/"), env["DT_READ_TOKEN"]
    out.mkdir(parents=True, exist_ok=True)
    failed = 0
    for f in sorted((pathlib.Path(__file__).parent / "dql").glob("*.dql")):
        dql = f.read_text().replace("{from}", start).replace("{to}", end)
        try:
            res = run_query(base, token, dql)
            (out / (f.stem + ".json")).write_text(json.dumps(res, indent=1))
            print(f"{f.stem}: {len(res.get('records', []))} records")
        except (urllib.error.HTTPError, RuntimeError) as e:
            failed += 1
            print(f"{f.stem}: FAILED {getattr(e, 'code', '')} {e}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
