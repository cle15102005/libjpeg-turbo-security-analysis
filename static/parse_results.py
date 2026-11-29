#!/usr/bin/env python3
import csv
import glob
import os
import re
import xml.etree.ElementTree as ET

RESULTS_DIR = os.path.join("static", "results")
VERSIONS = [("v2.0.1", "v201"), ("v2.1.5", "v215")]

FIELDNAMES = [
    "version",
    "tool",
    "severity",
    "rule_id",
    "file",
    "line",
    "function",
    "message",
    "triage_status",
    "cve_related",
    "notes",
]


def parse_cppcheck(xml_path, version_label):
    rows = []
    if not os.path.exists(xml_path):
        print(f"[WARN] Missing {xml_path}")
        return rows

    root = ET.parse(xml_path).getroot()
    for err in root.findall(".//errors/error"):
        loc = err.find("location")
        file_path = loc.attrib.get("file", "") if loc is not None else ""
        line = loc.attrib.get("line", "") if loc is not None else ""
        rows.append(
            {
                "version": version_label,
                "tool": "cppcheck",
                "severity": err.attrib.get("severity", ""),
                "rule_id": err.attrib.get("id", ""),
                "file": os.path.basename(file_path) if file_path else "",
                "line": line,
                "function": "",
                "message": err.attrib.get("msg", ""),
                "triage_status": "",
                "cve_related": "",
                "notes": "",
            }
        )
    return rows


def extract_comment(html_text, key):
    m = re.search(rf"<!--\s*{key}\s+(.*?)\s*-->", html_text)
    return m.group(1).strip() if m else ""


def parse_scan_build(scan_dir, version_label):
    rows = []
    html_files = sorted(
        glob.glob(os.path.join(scan_dir, "**", "report-*.html"), recursive=True)
    )
    for html_path in html_files:
        with open(html_path, "r", encoding="utf-8", errors="replace") as f:
            content = f.read(8192)  # Metadata nam ngay dau file HTML

        bug_desc = extract_comment(content, "BUGDESC")
        bug_type = extract_comment(content, "BUGTYPE")
        bug_cat = extract_comment(content, "BUGCATEGORY")
        bug_file = extract_comment(content, "BUGFILE")
        bug_line = extract_comment(content, "BUGLINE")
        func_name = extract_comment(content, "FUNCTIONNAME")

        rows.append(
            {
                "version": version_label,
                "tool": "scan-build",
                "severity": bug_cat or "warning",
                "rule_id": bug_type,
                "file": os.path.basename(bug_file) if bug_file else "",
                "line": bug_line,
                "function": func_name,
                "message": bug_desc,
                "triage_status": "",
                "cve_related": "",
                "notes": "",
            }
        )
    return rows


def write_csv(path, rows):
    with open(path, "w", newline="", encoding="utf-8-sig") as f:
        writer = csv.DictWriter(f, fieldnames=FIELDNAMES)
        writer.writeheader()
        writer.writerows(rows)


def main():
    all_rows = []
    for ver_label, tag in VERSIONS:
        xml_path = os.path.join(RESULTS_DIR, f"cppcheck_{tag}.xml")
        scan_dir = os.path.join(RESULTS_DIR, f"scan_build_{tag}")
        all_rows.extend(parse_cppcheck(xml_path, ver_label))
        all_rows.extend(parse_scan_build(scan_dir, ver_label))

    priority_rows = [
        r
        for r in all_rows
        if r["tool"] == "scan-build"
        or r["severity"] in {"error", "warning", "portability"}
    ]

    all_csv = os.path.join(RESULTS_DIR, "static_findings_all.csv")
    prio_csv = os.path.join(RESULTS_DIR, "static_findings_priority.csv")
    write_csv(all_csv, all_rows)
    write_csv(prio_csv, priority_rows)

    print(f"[*] Exported {len(all_rows)} total findings -> {all_csv}")
    print(f"[*] Exported {len(priority_rows)} priority findings -> {prio_csv}\n")

    print("=== PRIORITY FINDINGS (FOR MANUAL TRIAGE) ===")
    for r in priority_rows:
        print(
            f"[{r['version']}] {r['tool']:10s} | {r['severity']:15s} | "
            f"{r['file']}:{r['line']} | {r['rule_id']} | {r['message']}"
        )


if __name__ == "__main__":
    main()