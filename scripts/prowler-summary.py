#!/usr/bin/env python3
"""Turn a Prowler OCSF JSON report into a Markdown summary of the findings.

    python3 scripts/prowler-summary.py <prowler-*.ocsf.json> <mode> [compliance-dir] > summary.md
"""
import csv
import glob
import json
import os
import sys
from collections import Counter

SEV_ORDER = ["critical", "high", "medium", "low", "informational"]


def cell(text, limit=160):
    text = " ".join(str(text or "").split()).replace("|", "\\|")
    return text if len(text) <= limit else text[: limit - 1] + "…"


def main():
    path, mode = sys.argv[1], sys.argv[2]
    with open(path) as f:
        findings = json.load(f)

    rows = []
    for f in findings:
        res = (f.get("resources") or [{}])[0]
        rows.append({
            # Muted findings (scripts/prowler-mutelist.yaml) are "Suppressed" in OCSF.
            "status": "MUTED" if f.get("status") == "Suppressed" else (f.get("status_code") or "").upper(),
            "severity": (f.get("severity") or "").lower(),
            "check": f.get("metadata", {}).get("event_code", ""),
            "service": res.get("group", {}).get("name", "") or f.get("finding_info", {}).get("type", ""),
            "resource": res.get("name") or res.get("uid", ""),
            "title": f.get("finding_info", {}).get("title", ""),
            "detail": f.get("status_detail") or f.get("message", ""),
        })

    status = Counter(r["status"] for r in rows)
    fails = [r for r in rows if r["status"] == "FAIL"]
    sev = Counter(r["severity"] for r in fails)

    print(f"# Prowler results: {mode} mode\n")
    print(f"Source: `{path}`\n")
    print("| Status | Findings |\n|---|---|")
    for s in ("FAIL", "PASS", "MANUAL", "MUTED"):  # MUTED = accepted / out of scope
        if status.get(s):
            print(f"| {s} | {status[s]} |")
    print(f"| **Total** | **{len(rows)}** |\n")

    print("## Failed checks by severity\n")
    print("| Severity | FAIL |\n|---|---|")
    for s in SEV_ORDER:
        if sev.get(s):
            print(f"| {s} | {sev[s]} |")
    print()

    print("## Failed checks\n")
    print("| Severity | Check | Service | Resource | Detail |\n|---|---|---|---|---|")
    fails.sort(key=lambda r: (SEV_ORDER.index(r["severity"]) if r["severity"] in SEV_ORDER else 9,
                              r["service"], r["check"], r["resource"]))
    for r in fails:
        print(f"| {r['severity']} | `{r['check']}` | {cell(r['service'], 30)} | "
              f"{cell(r['resource'], 40)} | {cell(r['detail'])} |")
    print()

    if len(sys.argv) > 3:
        compliance(sys.argv[3])


def compliance(directory):
    """One section per framework: requirements with at least one FAIL."""
    csv.field_size_limit(1 << 30)
    for path in sorted(glob.glob(os.path.join(directory, "*.csv"))):
        with open(path, newline="") as f:
            rows = list(csv.DictReader(f, delimiter=";"))
        if not rows:
            continue
        reqs = {}
        for r in rows:
            req = reqs.setdefault(r["REQUIREMENTS_ID"], {
                "desc": r.get("REQUIREMENTS_DESCRIPTION") or r.get("REQUIREMENTS_NAME", ""),
                "section": r.get("REQUIREMENTS_ATTRIBUTES_SECTION", ""),
                "status": set(), "checks": set()})
            # A muted failure (scripts/prowler-mutelist.yaml) counts as MUTED, not FAIL.
            status = "MUTED" if r["STATUS"] == "FAIL" and r.get("MUTED", "").lower() == "true" else r["STATUS"]
            req["status"].add(status)
            if status == "FAIL":
                req["checks"].add(r["CHECKID"])
        fail = {k: v for k, v in reqs.items() if "FAIL" in v["status"]}
        muted = {k: v for k, v in reqs.items() if "FAIL" not in v["status"] and "MUTED" in v["status"]}
        passed = sum(1 for v in reqs.values() if "FAIL" not in v["status"] and "MUTED" not in v["status"] and "PASS" in v["status"])
        name = rows[0].get("NAME") or rows[0].get("FRAMEWORK") or os.path.basename(path)
        print(f"## Compliance: {name}\n")
        print(f"Requirements evaluated: {len(reqs)} · FAIL: {len(fail)} · PASS: {passed} · "
              f"MUTED (accepted / out of scope): {len(muted)} · "
              f"other (manual / no resource): {len(reqs) - len(fail) - passed - len(muted)}\n")
        print("| Requirement | Section | Description | Failed checks |\n|---|---|---|---|")
        def key(k):
            return [int(p) if p.isdigit() else p for p in k.replace(".", " ").split()]
        for k in sorted(fail, key=key):
            v = fail[k]
            print(f"| {k} | {cell(v['section'], 40)} | {cell(v['desc'], 90)} | "
                  f"{', '.join(f'`{c}`' for c in sorted(v['checks']))} |")
        print()


if __name__ == "__main__":
    main()
