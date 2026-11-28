# AFL++ Campaign: tjDecompress2() - libjpeg-turbo v2.0.1

- Target API: tjDecompress2()
- Target version: libjpeg-turbo v2.0.1
- Fuzzer: AFL++ 5.04a
- Duration: 6 hours (21600 seconds)
- Seeds: /workspace/tv2/seeds/jpeg
- Harness: /workspace/tv2/build/afl_tjdecompress2_v201

## CVE Context
- CVE-2018-14498: Not confirmed as triggered in this campaign.
- CVE-2020-13790: Not confirmed as triggered in this campaign.
- CVE-2021-46822: Previously reproduced through tjLoadImage(), not confirmed through tjDecompress2().

## Results
- Total executions: 47.4M
- Execution speed: 1629 exec/sec (resume session display)
- Cycles completed: 13.9k
- Corpus count: 7
- Map density: 20.00% / 36.67%
- Stability: 100%
- New finds: 3
- Saved crashes: 0
- Saved hangs: 0
- Total timeouts: 183k (resume session display)
- Pending: 0

## Conclusion
The 6-hour AFL++ campaign completed within the configured time limit.
No crashes or hangs were saved during this campaign.
The additional 2-hour resume session produced no new corpus entries.
No new vulnerabilities or PoCs were confirmed.
