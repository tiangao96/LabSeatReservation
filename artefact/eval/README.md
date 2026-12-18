# artefact/eval — raw results and their manuscript mapping

Every number quoted in the manuscript can be traced to a file in this folder.
JSON results are the raw harness output; the SQL files are the queries behind the
aggregate tables; the `.md` file records the GitHub snapshot of Table 2.

| File | Manuscript output | Produced by |
|---|---|---|
| `out_verify.json` | **Table 4** (rule validation, 8/8 passed, cases C1–C8) | `bench/verify.py` (asserts the API result *and* the underlying DB state for C3 no-partial-approval, C5 group scope, C8 occupancy release) |
| `out_race_base.json` | **Table 5** (race experiment, guard *disabled*) and **Figure 8** (duplicate rate) | `bench/bench.py race` with guard removed |
| `out_race_guard.json` | **Table 5** (race experiment, guard *enabled*) and **Figure 8** | `bench/bench.py race` |
| `out_latency5.json` | **Table 6** (read-path latency/throughput) and **Figure 9** (P95 latency) | `bench/bench5.py latency` |
| `out_latency_s1.json` | reference only (earlier single-round latency run) | `bench/bench.py latency` |
| `scale5_s1.json` / `scale5_s10.json` / `scale5_s50.json` | **Figure 10** (median latency at 190 / 1,900 / 9,500 workstations) | `bench/bench5.py scale` |
| `scale_s1.json` / `scale_s10.json` / `scale_s50.json` | reference only (earlier single-shot scale probe) | `bench/scale_probe.py` |
| `prod_stats.sql` → `out_prod_stats.json` | **Table 7** (operational quantities, 26 Oct 2026) | run against the production schema; `out_prod_stats.json` is the anonymised COUNT/SUM aggregate output |
| `area_month_reconcile.sql` | Section 2.4 accounting, Eq. (4) seat-months and Eq. (5) area-months | run against `lab_reservation` |
| `migration_2026_11_area_snapshot.sql` | Eq. (5) / **Figure 4** (workstation_area_snapshot column) | DDL migration |
| `table2_github_snapshot.md` | **Table 2** (GitHub snapshot of adjacent systems, 26 Oct 2026) | GitHub REST API |
| `fig5_mentor_group_a_example.sql` | **Figure 5** (Mentor Group A monthly accounting example) | self-contained example |

The three data figures can be regenerated from these JSON files with
`bench/plot_figures.py`; the schema diagram and the Figure 5 example with
`bench/plot_schema.py` and `bench/plot_fig5.py` respectively.
