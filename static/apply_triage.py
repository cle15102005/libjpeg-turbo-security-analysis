#!/usr/bin/env python3
import csv
import os

PRIO_CSV = os.path.join("static", "results", "static_findings_priority.csv")


def classify(row):
    tool = row["tool"]
    rule = row["rule_id"]
    fname = row["file"]

    if tool == "cppcheck":
        if rule in {"arrayIndexOutOfBoundsCond", "negativeIndex"}:
            return (
                "FP",
                "None",
                "Guard check calls ERREXIT (longjmp) before array access; Cppcheck lacks noreturn model.",
            )
        if rule == "shiftTooManyBitsSigned":
            return (
                "TP (Non-Security)",
                "None",
                "Portability/UB: shifting signed 32-bit int by 31 bits; not a security vulnerability on x86-64.",
            )

    if tool == "scan-build":
        if rule == "Dead assignment":
            return (
                "TP (Non-Security)",
                "None",
                "Code quality: last return value assigned to scanptr is never read.",
            )
        if rule == "Function call with invalid argument" and fname == "rdbmp.c":
            return (
                "FP",
                "None",
                "v2.0.1 already checks (headerSize < 12 || headerSize > 64) with ERREXIT; disappears in v2.1.5 due to added bfOffBits constraint.",
            )
        if rule == "Division by zero" and fname == "rdppm.c":
            return (
                "FP",
                "None",
                "maxval <= 0 is rejected earlier via ERREXIT; analyzer misses longjmp noreturn.",
            )
        if rule == "Dereference of null pointer" and fname == "jdhuff.c":
            return (
                "FP",
                "None",
                "Lines 178-179 check (htbl == NULL) and call ERREXIT1 before dereferencing htbl->bits.",
            )
        if rule == "Bitwise shift" and fname == "jdhuff.c":
            return (
                "FP",
                "None",
                "Infeasible path: analyzer treats entry/Huffman bit count as unconstrained (>= 57), whereas JPEG Huffman lengths are bounded to <= 16 bits.",
            )

    return ("Needs Review", "None", "")


def main():
    with open(PRIO_CSV, "r", encoding="utf-8-sig", newline="") as f:
        rows = list(csv.DictReader(f))
        fieldnames = list(rows[0].keys())

    for r in rows:
        status, cve, note = classify(r)
        r["triage_status"] = status
        r["cve_related"] = cve
        r["notes"] = note

    with open(PRIO_CSV, "w", encoding="utf-8-sig", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)

    print(f"[*] Updated triage annotations for {len(rows)} rows in {PRIO_CSV}")


if __name__ == "__main__":
    main()