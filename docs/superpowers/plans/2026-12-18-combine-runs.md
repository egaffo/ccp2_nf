# Combine runs in the pipeline: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** after the CirComPara2 runs, combine the project's samples with
ccp2tools and save `prj_comb_runs.rds` plus the per-lane linear backsplice
counts, in `CCP2_combined/`.

**Architecture:** one R script with three subcommands, run in the CirComPara2
container by four new Nextflow processes: `bundleRun` (per lane, hard-link copy
of a run into one folder named after the lane), `reliableCircs` (one task),
`linBksCount` (per lane), `combineRuns` (one task).

**Tech Stack:** Nextflow 25.10 DSL2, SLURM, Docker, R with ccp2tools 0.3.1
(image `egaffo/circompara2:v0.2.0`).

**Spec:** `docs/superpowers/specs/2026-12-18-combine-runs-design.md`

## Global Constraints

- Works with `egaffo/circompara2:v0.2.0` (ccp2tools 0.3.1): exported functions
  only, plus `ccp2tools:::.lin_key` for matching stored counts.
- `runCCP2` is not changed (a changed script would rerun every sample on
  `-resume`).
- Parameters: `--combine` (default `true`), `--groups` (default `null`),
  `--min_methods` 2, `--min_reads` 2.
- Strandedness: `LIB_STRANDNESS` in `vars.py`, else `--rna-strandness` in
  `HISAT2_EXTRA_PARAMS`; codes '' 0, F/FR 1, R/RF 2. Stop if the lanes' own
  stored counts have another `strand_specific`.
- Outputs in `CCP2_combined/` (publish mode link): `prj_comb_runs.rds`,
  `lin_bks/<lane>/bks_lin_frag_counts.csv.gz`, `groups.csv`.
- Resources: `linBksCount` 1 CPU, 8 GB; `combineRuns` 4 CPUs, 16 GB.
- No server paths in committed files (the repo is published on GitHub).

## Review Focus

- A lane whose reliable circRNAs are all in its own stored file: writes an
  empty (header-only) file, and the combine still recycles everything.
- `--groups` with a lane missing: stop before any combine task, naming the
  lane. Extra rows (lanes not in `meta.csv`): warning, ignored.
- No reliable circRNA in the project: `linBksCount` writes empty files and
  `combineRuns` still saves the object (ccp2tools returns empty matrices).
- Runs without their own stored counts (older CirComPara2): every reliable
  circRNA is counted in that lane.
- Single-end projects (`--libtype=se`): same steps; counting identifies
  fragments by read name, no setting.

---

### Task 1: R script `scripts/R/ccp2_combine.R`

**Files:** Create `scripts/R/ccp2_combine.R`.

**Interfaces (command line, run with `Rscript`):**
- `ccp2_combine.R reliable --runs <dir>... --groups <csv|NA> --min_methods N --min_reads N --out reliable_circs.txt`
  writes one circRNA ID per line (`combine_ccp2_runs(..., merge_lin_bks = FALSE, merge_lin = FALSE, gtf_file = NULL)`, IDs of `circ_read_count_mt`).
- `ccp2_combine.R linbks --run <dir> --circs reliable_circs.txt --out bks_lin_frag_counts.csv.gz`
  counts, with `write_lin_bks_counts()`, the IDs whose `.lin_key()` is not in
  the run's own `bks_lin_frag_counts.csv` for that lane; header-only file if
  none.
- `ccp2_combine.R combine --runs <dir>... --linbks <dir>... --groups <csv|NA> --min_methods N --min_reads N --cpus N --out prj_comb_runs.rds`
  `combine_ccp2_runs(merge_lin_bks = FALSE)` then `add_lin_bks_counts(recycle = TRUE, files = c(runs, linbks))`;
  stops if any pair was counted from a BAM file (message "counting the other
  0" expected); saves with attribute `ccp2_nf_combine` = list of settings and
  ccp2tools version.
- Strandedness helper `strand_specific_from_vars(vars_file)` used by all three.

- [ ] Step 1: test in the image on the 4 test runs of a test project
  (lanes s1,s2 -> A; s3,s4 -> B): reliable -> linbks x4 -> combine; then in R
  from scratch with `recycle = FALSE` and the same groups:
  `all.equal(pipeline, scratch, check.attributes = FALSE)` is `TRUE`; also
  without groups.
- [ ] Step 2: test the empty cases: a circ list fully contained in the own
  file gives a header-only file; an empty circ list too.
- [ ] Step 3: commit.

### Task 2: Nextflow processes and parameters

**Files:** Modify `scripts/tasks.nf`, `scripts/main.nf`, `config/nextflow.config`.

- `bundleRun` (executor local, no container): input the `runCCP2` tuple;
  `mkdir ${sample_id}` and `cp -rlL` of meta.csv, vars.py,
  circular_expression, linear_expression, read_statistics, samples into it;
  output `path(sample_id)`.
- `reliableCircs`, `linBksCount`, `combineRuns`: container
  `params.ccp2_image`, the R script staged as an input file; `linBksCount` and
  `combineRuns` publish to `CCP2_combined` (`lin_bks/<lane>/...` via saveAs).
- `main.nf`: params; validate `--groups` against the `meta.csv` sample names
  before the combine (stop naming missing lanes; warn on extra ones); copy
  the groups file to `CCP2_combined/groups.csv`.
- Config: resources of `linBksCount` and `combineRuns`.

- [ ] Step 1: SLURM run in the test project with `-resume` and `--groups`:
  only the new steps run; the saved object equals the Task 1 scratch result.
- [ ] Step 2: second `-resume`: nothing reruns. `--combine=false`: no new
  tasks. A groups file missing a lane: stops with the lane named, exit != 0.
- [ ] Step 3: merge test: two projects (A = s1,s2; B = s3,s4, each run as its
  own pipeline with `-resume`-free copies of the runs not needed: reuse the
  bundles), merged in R as in the spec; message shows recycled counts and the
  result equals the from-scratch merge.
- [ ] Step 4: commit.

### Task 3: README and template

**Files:** Modify `README.md`, `scripts/run_ccp2nf.sh` (comment line for
`--groups`, `--combine=false`).

- [ ] Step 1: README section "Combined object": outputs, `--groups` format,
  merging projects later (the spec's R code).
- [ ] Step 2: check no server paths: `git grep -nE 'sharedfs|/home/'` empty.
- [ ] Step 3: commit.
