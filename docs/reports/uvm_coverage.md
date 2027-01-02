# UVM job coverage

Run `bash scripts/run_uvm_interfaces.sh` from the repository root. The runner
reports a fresh log directory. Its 4 and 8 subdirectories each contain a
coverage.csv with directed, seeded and combined job hits for 78 bins.

The UVM subscriber observes monitor transactions and counts a job on its
first skip-count read after output TLAST. It samples actual zeros in accepted
beats and differences in sink stall counters. Python merges only coverage.log
and random-*.log for each size. The default sweep has 54 directed jobs plus
36 jobs for each of seeds 42 and 2027. Each seed includes six partially
directed jobs. Other regression tests do not contribute to these totals.

| Bins | Definition |
|---:|---|
| 54 | Mode × ReLU × weight profile × activation profile |
| 10 | Presence of -128, -1, 0, 1 or 127 separately in weights and activations |
| 3 | Accepted activation rows per job (1, 2–15, 16) |
| 3 | No output stall, ordinary stall, final-beat stall |
| 5 | Raw negative, zero or positive outputs and ReLU zero or positive outputs |
| 3 | None, some or all logical MACs skipped |

Dense means no zeros, mixed means some zeros and zero means all zeros.
One job may hit several bins. Counts are per job, including for operands
and stalls. The directed test pairs dense, mixed and zero weight profiles
with 1, 4 and 16 rows respectively. Length is covered separately from the
54-way cross. A missing bin or record count mismatch fails the run.
This is functional coverage for the listed scenarios, independent of RTL
code coverage and simulator-native coverage databases.
