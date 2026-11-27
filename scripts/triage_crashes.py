#!/usr/bin/env python3
"""
Triage and deduplicate AFL++ crashes using ASan stack traces,
and classify them into Group A (3 target CVEs), Group B (other known v2.0.1 CVEs),
or Group C (new / unclassified).
"""
import argparse
import hashlib
import os
import re
import shutil
import subprocess
from pathlib import Path

# Known signatures for target CVEs (Group A) - expand if needed after PoC baseline
GROUP_A_PATTERNS = [
    r"get_8bit_row",       # CVE-2018-14498 (rdbmp.c)
    r"get_text_rgb_row",   # CVE-2020-13790 (rdppm.c)
    r"get_rgb_row",        # CVE-2020-13790 / rdppm.c
    r"get_word_rgb_row",   # rdppm.c
    r"read_pbm_integer",   # CVE-2021-46822 (rdppm.c)
    r"start_input_ppm",    # rdppm.c
]

# Other known v2.0.1 CVE patterns (Group B)
GROUP_B_PATTERNS = [
    r"get_24bit_row",
    r"preload_image",
    r"rdbmp\.c",
    r"rdtarga\.c",
]


def run_asan(binary: Path, crash_file: Path) -> str:
    proc = subprocess.run(
        [str(binary), "-outfile", "/dev/null", str(crash_file)],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        errors="replace",
        timeout=10,
    )
    return proc.stdout


def extract_signature(asan_output: str):
    err_match = re.search(r"ERROR: (AddressSanitizer|UndefinedBehaviorSanitizer): ([\w-]+)", asan_output)
    err_type = f"{err_match.group(1)}:{err_match.group(2)}" if err_match else "Unknown"
    frames = re.findall(r"#\d+\s+0x[0-9a-fA-F]+\s+in\s+(\S+)\s+(\S+)", asan_output)
    top_frames = frames[:3]
    sig_str = err_type + "|" + "|".join(f"{fn}@{loc}" for fn, loc in top_frames)
    sig_hash = hashlib.sha1(sig_str.encode()).hexdigest()[:10]
    return sig_hash, err_type, top_frames


def classify_crash(asan_output: str) -> str:
    for pat in GROUP_A_PATTERNS:
        if re.search(pat, asan_output):
            return "group_a_target_cves"
    for pat in GROUP_B_PATTERNS:
        if re.search(pat, asan_output):
            return "group_b_other_known"
    return "group_c_new_or_unknown"


def main():
    parser = argparse.ArgumentParser(description="Deduplicate and classify AFL++ crashes.")
    parser.add_argument("--crashes-dir", required=True, help="Path to AFL++ default/crashes")
    parser.add_argument("--binary", default="/workspace/build/cjpeg_v201_asan", help="ASan binary path")
    parser.add_argument("--out-dir", default="/workspace/results/crashes_cjpeg", help="Output triage directory")
    args = parser.parse_args()

    crashes_dir = Path(args.crashes_dir)
    binary = Path(args.binary)
    out_dir = Path(args.out_dir)

    for grp in ["group_a_target_cves", "group_b_other_known", "group_c_new_or_unknown"]:
        (out_dir / grp).mkdir(parents=True, exist_ok=True)

    seen_hashes = {}
    summary_lines = []

    for crash_file in sorted(crashes_dir.iterdir()):
        if not crash_file.is_file() or crash_file.name == "README.txt":
            continue
        output = run_asan(binary, crash_file)
        sig_hash, err_type, top_frames = extract_signature(output)
        if sig_hash in seen_hashes:
            continue  # Deduplicate by ASan stack trace

        group = classify_crash(output)
        seen_hashes[sig_hash] = (crash_file.name, group, err_type, top_frames)

        dest_file = out_dir / group / f"{sig_hash}_{crash_file.name}"
        shutil.copy2(crash_file, dest_file)
        (out_dir / group / f"{sig_hash}_{crash_file.name}.asan.log").write_text(output, encoding="utf-8")

        frames_str = " -> ".join(f"{fn} ({loc})" for fn, loc in top_frames)
        summary_lines.append(f"[{group}] {sig_hash} | {err_type} | {frames_str} | sample={crash_file.name}")

    summary_path = out_dir / "triage_summary.txt"
    summary_path.write_text("\n".join(summary_lines) + "\n", encoding="utf-8")
    print(f"[+] Triaged {len(seen_hashes)} unique crashes. Summary saved to {summary_path}")


if __name__ == "__main__":
    main()
