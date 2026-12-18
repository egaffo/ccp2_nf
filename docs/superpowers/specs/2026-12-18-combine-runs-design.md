# Combine the samples of a project in the pipeline

Date: 2026-12-18. Status: proposed.

## Intent

After the CirComPara2 runs, ccp2_nf combines all the samples of the project
with ccp2tools, as one would do in an R session, and saves the result:

1. a project analysed on its own (ccp2tools, cohbrat) starts from the saved
   object instead of combining again;
2. when projects are merged later, the linear backsplice counts already
   computed for a project are reused, so only the circRNAs new to each project
   are counted from the BAM files.

## Goals

- The saved object (`prj_comb_runs.rds`) is the list returned by
  `combine_ccp2_runs()`, the same one an R session gets with the same
  settings, lane groups included.
- The linear backsplice counts computed in the project are saved per lane, in
  the format ccp2tools recycles (`bks_lin_frag_counts.csv.gz`).
- Lane groups come from an optional, explicit file.
- Works with the CirComPara2 image the pipeline already uses
  (`egaffo/circompara2:v0.2.0`, ccp2tools 0.3.1): no new image and no new
  ccp2tools release needed.

## Non-goals

- Merging several projects in the pipeline (done in R, see "Merging projects
  later").
- Changing cohbrat. Its templates can load the object later (separate change).
- `SummarizedExperiment` objects: cohbrat makes them with its own sample table.

## Anti-goals

- An object that differs from what `combine_ccp2_runs()` gives in R with the
  same settings (for example by grouping lanes after the reliability filter:
  on a project with 82 lanes that loses 12% of the reliable circRNAs).
- Counts saved with settings that do not match the library: the counting
  settings are stored with the counts, and ccp2tools reuses only matching ones.

## Approaches considered

1. Combine without lane groups and sum the lanes in R later. Rejected: the
   reliability filter is applied per lane instead of per sample (82-lane project: 46,239
   reliable circRNAs grouped, 40,526 per lane).
2. Keep a per-lane circRNA table in an ungrouped object and re-filter in R.
   Rejected: the linear counts of the circRNAs regained in R must be counted
   from the BAM files again.
3. Lane groups as a pipeline input, explicit file (chosen by the user).

Where the new linear counts are saved: one set of per-lane files next to the
object (chosen), rather than written back into each sample's CirComPara2
folder (stale counts if a sample is rerun, and outputs changed from outside).

## Design

New parameters (`scripts/main.nf`):

- `--combine` (default `true`): `false` skips the three steps below.
- `--groups` (default none): CSV with a header and two columns, the lane (the
  sample name in `meta.csv`) and the sample it belongs to. Every name in
  `meta.csv` must be in it; the pipeline stops before the combine steps
  otherwise. Without it, each name in `meta.csv` is a sample.
- `--min_methods`, `--min_reads` (default 2 and 2, as `combine_ccp2_runs()`).

Library strandedness is read from `LIB_STRANDNESS` in `vars.py`, with the same
codes as CirComPara2 ('' 0, F/FR 1, R/RF 2), so that the counts CirComPara2
saved in each run are recycled.

Three new processes, in the CirComPara2 container (`params.ccp2_image`):

1. `reliableCircs`, one task after all `runCCP2`: `combine_ccp2_runs()` with
   the groups, `merge_lin_bks = FALSE`, `merge_lin = FALSE`, `gtf_file = NULL`;
   writes the reliable circRNA IDs. Fast (reads the circRNA tables only).
2. `linBksCount`, one task per lane, in parallel (SLURM jobs): counts with
   `write_lin_bks_counts()` the reliable circRNAs that are not in the lane's
   own `bks_lin_frag_counts.csv` (written by CirComPara2), in the lane's
   HISAT2 BAM file. The lane's own counts are not repeated, so no circRNA x
   lane pair is stored twice.
3. `combineRuns`, one task: `combine_ccp2_runs()` with the groups and
   `merge_lin_bks = FALSE`, then `add_lin_bks_counts()` with the run folders
   and the `linBksCount` outputs as files, `recycle = TRUE`: all pairs are
   found stored, none is counted. Saves `prj_comb_runs.rds`, with the settings
   and the ccp2tools version as attributes.

Outputs, published (link) in `CCP2_combined/`:

- `prj_comb_runs.rds`
- `lin_bks/<lane>/bks_lin_frag_counts.csv.gz`
- `groups.csv` (copy of the file used, if any)

Resources (config, changeable): `linBksCount` 1 CPU, 8 GB; `combineRuns`
4 CPUs, 16 GB (82 lanes with the human annotation: 10 GB peak, 16 minutes,
without the linear counting).

## Merging projects later

In R, with the same settings and the union of the lane groups:

```r
dirs   <- c(dirs_A, dirs_B)   # run folders of both projects
stored <- c("A/CCP2_combined/lin_bks", "B/CCP2_combined/lin_bks")
comb <- ccp2tools::combine_ccp2_runs(dirs, groups = groups,
                                     merge_lin_bks = FALSE, strand_specific = 2)
comb <- ccp2tools::add_lin_bks_counts(comb, c(dirs, stored), groups = groups,
                                      strand_specific = 2, recycle = TRUE)
```

Only the circRNAs found in one project and not in the other are counted in
the other project's BAM files. A ccp2tools argument to pass the stored folders
to `combine_ccp2_runs()` directly can come later.

## Known limits

- Adding samples to a project reruns `linBksCount` for every lane (the set of
  reliable circRNAs changes), not only for the new ones.
- Runs made with CirComPara2 older than 0.2.0 have no
  `bks_lin_frag_counts.csv`: `linBksCount` then counts all the reliable
  circRNAs in those lanes. Still correct, slower.

## Tests

- 4 test samples, run as 4 lanes of 2 samples with `--groups`: the saved
  object equals `combine_ccp2_runs()` + `add_lin_bks_counts()` run in R from
  scratch (`recycle = FALSE`) with the same groups (`all.equal`).
- Without `--groups`: equal to the R result without groups.
- `-resume`: nothing reruns; `--combine=false`: no `CCP2_combined`.
- A `--groups` file missing a lane: the pipeline stops with a message.
- Merging two projects as above recycles the stored counts (message
  "Recycled ...") and equals the from-scratch merge.

## Left to the builder

Process and script names, how the R code is shipped (a script in `bin/`),
error messages, README text.
