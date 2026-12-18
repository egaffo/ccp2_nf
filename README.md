---
title: CCP2_NF
subtitle: A Nextflow wrapper for CirComPara2
output: 
  html_document: 
    toc: yes
    number_sections: no
---

## Quick usage

Copy the `config/nextflow.config` file into your project directory.

Modify the nextflow.config file to add custom volumes to the Docker run line:

``` bash
runOptions = '-u $(id -u):$(id -g) -v /sourcedatadir:/sourcedatadir -v /prjdir:/prjdir'
```

Run with Nextflow:

``` bash
nextflow run /path/to/ccp2_nf/scripts/main.nf --metafile=meta.csv --varsfile=/path/to/ccp2_project_dir/vars.py
```

N.B.: the `meta.csv` file must be declared in the `vars.py` as follows:

``` python
META = 'meta.csv'
```

For single-end samples add `--libtype=se` (see [Single-end samples](#single-end-samples)).

Run the analysis.

The combined samples are in `CCP2_combined/prj_comb_runs.rds` (see [Collect and analyse the results](#5-collect-and-analyse-the-results)).

## Extended "How to use"

### 1. Prepare your project directory structure

``` bash
## N.B.: better to use an absolute path for the $PRJ_DIR env variable
PRJ_DIR=/path/to/projectName

TOOLS_DIR=$PRJ_DIR/tools
CCP2_DIR=$PRJ_DIR/ccp2

mkdir $PRJ_DIR
mkdir $TOOLS_DIR
mkdir $CCP2_DIR
mkdir $PRJ_DIR/R_$PRJ_DIR
```

### 2. Install the required software

#### 2.1 Install Nextflow

Here, we make a local copy of the Nextflow installation with a basic procedure.

However, you may want to use a Nextflow instance already installed on your system. For more detailed instructions on how to install Nextflow, please visit <https://www.nextflow.io/docs/latest/install.html>.

``` bash
cd $TOOLS_DIR

mkdir nf
cd nf
curl -s https://get.nextflow.io | bash
chmod +x nextflow

cd $PRJ_DIR
```

#### 2.2 CCP2_NF

Clone the ccp2_nf git repository:

``` bash
cd $TOOLS_DIR
git clone https://github.com/egaffo/ccp2_nf.git
```

Now all the Nextflow scripts are in the `$TOOLS_DIR/ccp2_nf` directory.

### 3. Set configuration files

#### 3.1 Nextflow configuration

You need to set specific parameters in the Nextflow configuration file to match your environment.

First, get the `nextflow.config` template into your working directory:

``` bash
cp $TOOLS_DIR/ccp2_nf/config/nextflow.config $CCP2_DIR/nextflow.config
```

Set the CirComPara2 Docker image to use:

``` bash
params.ccp2_image = 'egaffo/circompara2:v0.2.0'
```

By default Docker downloads the image from Docker Hub on each node that does not have it. If the nodes cannot download it, save the image to a file in a folder that all the nodes can read, and set its path: each node then loads the image from the file the first time it runs a CirComPara2 task.

``` bash
docker save egaffo/circompara2:v0.2.0 | gzip > /shared/docker_images/circompara2_v0.2.0.tar.gz
```

``` bash
params.ccp2_image_file = '/shared/docker_images/circompara2_v0.2.0.tar.gz'
```

Now, set custom parameters according to your running environment. For instance, to include the source data and the project directories as Docker volumes, you will change the `runOptions` line in the `docker` section.

``` bash
## nextflow.config 
...
runOptions = '-u $(id -u):$(id -g) -v /sourcedatadir:/sourcedatadir -v /prjdir:/prjdir'
```

Moreover, you can tune the number of CPUs each CirComPara2 instance can use by modifying the cpus parameter in the runCCP2 process section:

``` bash
cpus = 8
```

Mind that the `cpus` parameter must be twice the number of CPUs declared in the `vars.py` file.

For instance, if `CPUS=8` in the `vars.py`then you have to set `cpus = 16` in the `nexflow.config`. This is required because the CirComPara2 Docker container runs two tasks in parallel; each task can use up to the `CPUS` number declared in the `vars.py`.

Another essential variable is the `process.executor`. By default, it is SLURM; change according to your computing environment and scheduler.

#### 3.2 CCP2 configuration

Make the `vars.py` file according to your settings. Please, refer to the [CirComPara2's manual](https://github.com/egaffo/circompara2) to know how to set the `vars.py` properly. Just remember to set the `CPUS` parameter according to the `nextflow.config` file.

The content of a typical `vars.py` will look like:

``` python
META = 'meta.csv'
CPUS = '8'

GENOME_FASTA    = '/sourcedatadir/annotation/Homo_sapiens.GRCh38.dna.primary_assembly.fa'
ANNOTATION      = '/sourcedatadir/annotation/Homo_sapiens.GRCh38.108.gtf'
GENEPRED        = '/sourcedatadir/annotation/Homo_sapiens.GRCh38.108.genePred.wgn'

PREPROCESSOR    = 'trimmomatic'
PREPROCESSOR_PARAMS = 'MAXINFO:40:0.5 LEADING:20 TRAILING:20 SLIDINGWINDOW:4:30 MINLEN:50 AVGQUAL:30'

GENOME_INDEX    = '/sourcedatadir/indexes/hisat2/Homo_sapiens.GRCh38.dna.primary_assembly'
SEGEMEHL_INDEX  = '/sourcedatadir/indexes/segemehl/Homo_sapiens.GRCh38.dna.primary_assembly.idx'
BWA_INDEX       = '/sourcedatadir/indexes/bwa/Homo_sapiens.GRCh38.dna.primary_assembly'
BOWTIE_INDEX    = '/sourcedatadir/indexes/bowtie/Homo_sapiens.GRCh38.dna.primary_assembly'
BOWTIE2_INDEX   = '/sourcedatadir/indexes/bowtie2/Homo_sapiens.GRCh38.dna.primary_assembly'
STAR_INDEX      = '/sourcedatadir/indexes/star/Homo_sapiens.GRCh38.dna.primary_assembly'

HISAT2_EXTRA_PARAMS = '--rna-strandness RF'
```

Make the `meta.csv` file; it will look like:

``` bash
file,sample,adapter
/sourcedatadir/dataset/S7_R1.fq.gz,S07,/circompara2/tools/Trimmomatic-0.39/adapters/TruSeq3-PE-2.fa
/sourcedatadir/dataset/S7_R2.fq.gz,S07,/circompara2/tools/Trimmomatic-0.39/adapters/TruSeq3-PE-2.fa
/sourcedatadir/dataset/S8_R1.fq.gz,S08,/circompara2/tools/Trimmomatic-0.39/adapters/TruSeq3-PE-2.fa
/sourcedatadir/dataset/S8_R2.fq.gz,S08,/circompara2/tools/Trimmomatic-0.39/adapters/TruSeq3-PE-2.fa
```

N.B.: The `adapter` column is optional and will be used by Trimmomatic during the preprocessing step of the CirComPara2 pipeline. You can use the adapter file path as in the example above, it will refer to the file embedded in the Docker container.

#### 3.3 Single-end samples {#single-end-samples}

By default each sample must have two lines in `meta.csv`, one for each mate file. For single-end samples write one line per sample, and add `--libtype=se` to the `nextflow run` command (also in your copy of `run_ccp2nf.sh`):

``` bash
nextflow run /path/to/ccp2_nf/scripts/main.nf --metafile=meta.csv --varsfile=/path/to/ccp2_project_dir/vars.py --libtype=se
```

All the samples of one run must be of the same type: run paired-end and single-end samples separately. With `--libtype=se`, only the first file of each sample is used. For stranded single-end libraries use `--rna-strandness R` or `F` in `HISAT2_EXTRA_PARAMS`, not `RF` or `FR`.

N.B.: CirComPara2 versions before 0.2.0 count the backsplice reads of single-end samples twice, unless `CIRC_MAPPING = 'SE'` is set in `vars.py`.

#### 3.4 Run script

Copy the run script into the directory with `meta.csv`, `vars.py` and `nextflow.config`:

``` bash
cp $TOOLS_DIR/ccp2_nf/scripts/run_ccp2nf.sh $CCP2_DIR
```

Set `CCP2NF_HOME` to the ccp2_nf directory, in your environment (e.g. `export CCP2NF_HOME=$TOOLS_DIR/ccp2_nf` in `~/.bashrc`) or at the top of your copy. Nextflow is taken from `$NEXTFLOW` if set, else from `$CCP2NF_HOME/tools/nextflow` if present, else from the `PATH`.

### 4. Run the analysis

``` bash
cd $CCP2_DIR
./run_ccp2nf.sh
```

The results are written in `CCP2_out`, one directory per sample. `CCP2_out/<sample>/run_info` records the software versions and the parameters of the run (CirComPara2 0.2.0 or later).

To continue an interrupted analysis, or after adding samples to `meta.csv`, run the script again: thanks to `-resume`, the finished samples are skipped. This needs the `work` directory. The files in `CCP2_out` are hard links to those in `work`: they take no extra space, and stay if you delete `work` when the analysis is complete. Conversely, deleting a sample from `CCP2_out` frees space only when `work` is deleted too. `work` and `CCP2_out` must be on the same disk, as they are by default.

When all the samples are done, the pipeline makes the [MultiQC](https://multiqc.info) report `multiQC_out/multiqc_report.html`, with one section per stage (raw reads, trimming, trimmed reads, linear alignment, circRNA alignments) and one table row per sample. Two more sections show the circRNA results of each sample: its circRNAs by the number of methods that detected them, and the backsplice reads of each method. It includes the samples in `meta.csv`. MultiQC runs in its own Docker container, downloaded the first time: there is nothing to install. If only the report fails, the results of the samples are kept and the pipeline goes on. Add `--multiqc=false` to the `nextflow run` command to skip it.

The report has no alignment section for the steps MultiQC has no logs for: BWA, segemehl and StringTie.

Each run of the script also writes `pipeline_info/trace_<date>_<time>.tsv` and `pipeline_info/report_<date>_<time>.html`, the Nextflow [trace and execution report](https://www.nextflow.io/docs/latest/reports.html): run time, CPU use and peak memory (`peak_rss`) of every task, useful to set the `cpus` and `memory` requests in `nextflow.config`. With `-resume`, the tasks skipped have status `CACHED` and no new measures: their measures are in the file of the run that executed them.

### 5. Collect and analyse the results

When all the samples are done, the pipeline also combines them with the `combine_ccp2_runs()` function of the `ccp2tools` package (<https://github.com/egaffo/ccp2tools>), in the CirComPara2 container, and saves the result in `CCP2_combined`:

- `prj_comb_runs.rds`: the list returned by `combine_ccp2_runs()` (circRNA and linear backsplice read counts, host genes, linear transcript expression, read statistics, gene annotation), as you would get in R with the same settings. Its `ccp2_nf_combine` attribute records the settings and the ccp2tools version;
- `lin_bks/<sample>/bks_lin_frag_counts.csv.gz`: the linear backsplice counts of the reliable circRNAs that the sample's own run did not count (circRNAs found in other samples), in the format ccp2tools reuses;
- `groups.csv`: the lane groups used, if any.

``` r
combined <- readRDS("CCP2_combined/prj_comb_runs.rds")
circ_se <- ccp2tools::to_summarized_experiment(combined, assay = "circrna")
```

Settings, as options of the `nextflow run` command:

- `--groups=lanes.csv`: samples sequenced in more than one lane, each lane run as a separate sample in `meta.csv`. A CSV file with a header and two columns, the lane (as in `meta.csv`) and the sample it belongs to:

  ``` text
  lane,sample
  S1_L001,S1
  S1_L002,S1
  ```

  The lanes are summed before the reliable circRNAs are selected, as `combine_ccp2_runs(groups = ...)` does. Every name of `meta.csv` must be in the file, otherwise the pipeline stops.
- `--min_methods`, `--min_reads` (default 2 and 2): reliable circRNAs, as in `combine_ccp2_runs()`.
- `--combine=false`: do not combine.

The library strandedness is taken from `vars.py` (`LIB_STRANDNESS`, or `--rna-strandness` in `HISAT2_EXTRA_PARAMS`), as CirComPara2 does.

The samples are combined only when all the samples of `meta.csv` ran: if one failed (e.g. with `errorStrategy = 'ignore'`), the pipeline warns and skips the combining; run it again to retry the failed sample and combine. Adding samples and running again updates `CCP2_combined`; the linear backsplice counts are then computed again for all the samples, as the set of reliable circRNAs changes.

#### Merging projects

To merge projects combined by the pipeline, give `add_lin_bks_counts()` the `lin_bks` folders of the projects too: only the circRNAs found in one project and not in the other are counted from the BAM files. Use the same settings (here, a reverse-stranded library) and the lane groups of all the projects:

``` r
dirs   <- c(dirs_A, dirs_B)   # CCP2_out/<sample> folders of both projects
stored <- c("A/CCP2_combined/lin_bks", "B/CCP2_combined/lin_bks")
comb <- ccp2tools::combine_ccp2_runs(dirs, groups = groups,
                                     merge_lin_bks = FALSE, strand_specific = 2)
comb <- ccp2tools::add_lin_bks_counts(comb, c(dirs, stored), groups = groups,
                                      strand_specific = 2, recycle = TRUE)
```
