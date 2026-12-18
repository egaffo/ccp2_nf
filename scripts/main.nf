// combining the samples. Defined here, before the include: the processes of
// tasks.nf see only the params defined before it
params.combine     = true // false: do not combine the samples (CCP2_combined)
params.groups      = null // CSV lane,sample: lanes summed into samples
params.min_methods = 2    // reliable circRNAs, as in combine_ccp2_runs()
params.min_reads   = 2

include { writeMeta; copyVars; runCCP2; addLinMapsToVars; multiQC;
          bundleRun; reliableCircs; linBksCount; combineRuns } from './tasks.nf'

workflow {
  
  params.metafile   = "meta.csv"
  params.varsfile   = "vars.py"
  params.linmaps    = null
  params.ccp2params = '-j2'
  params.libtype    = 'pe' //'pe': paired-end, 'se': single-end
  params.multiqc    = true // false: do not make the MultiQC report
  
  // split the original meta.csv file into pairs of FASTQ files for each sample
  meta2split =  Channel
                .fromPath(params.metafile)
                .splitCsv(header: true, sep: ",", strip: true)
                .map { row -> tuple(row.sample, row.file, row.adapter) }
                .groupTuple( by: [0, 2] )

  // generate one meta.csv file per sample
  writeMeta( meta2split, params.libtype )
  
  if(params.linmaps != null) {

    // read the list of pre-existing linear mapping files and prepare a channel
    linmaps2split =  Channel
                      .fromPath(params.linmaps)
                      .splitCsv(header: true, sep: ",", strip: true)
                      .map { row -> tuple(row.sample, row.bamfile) }

    // add the linear mapping varaiable to the vars.py file according to the sample
    vars_ch = addLinMapsToVars( params.varsfile, linmaps2split )

  } else {

    // just copy the vars.py file and pair it with each sample tag
    vars_ch = copyVars( writeMeta
                        .out
                        .sample_meta.map { it.first() }
                        .combine( Channel.fromPath( params.varsfile )))

  }
  
  // generate [meta.csv, vars.py] file pairs for each sample
  meta_vars_pairs = writeMeta.out.sample_meta.join(vars_ch.sample_vars)

  // run CirComPara2
  runCCP2( meta_vars_pairs, 
           params.ccp2params 
          )

  // combine the samples with ccp2tools: object and linear backsplice counts
  if(params.combine) {
    groups_file = params.groups ?
      file(params.groups, checkIfExists: true) :
      file("${projectDir}/../config/NO_GROUPS", checkIfExists: true)
    if(params.groups) {
      checkGroups(groups_file, file(params.metafile, checkIfExists: true))
    }
    rscript = file("${projectDir}/R/ccp2_combine.R", checkIfExists: true)

    // combine only if all the samples of meta.csv ran: with errorStrategy
    // 'ignore' a failed sample would be left out silently (with --groups, a
    // sample would get the counts of only some of its lanes)
    n_samples = file(params.metafile).splitCsv(header: true)
                  .collect { it.sample?.trim() }.unique().size()
    bundles = bundleRun( runCCP2.out[0] )
    run_dirs = bundles.map { it.last() }.collect(sort: true)
                 .filter { runs ->
                   if(runs.size() != n_samples) {
                     log.warn "Not combining the samples: ${runs.size()} of " +
                              "${n_samples} CirComPara2 runs finished. Run " +
                              "again (-resume) to retry the failed ones."
                   }
                   runs.size() == n_samples
                 }
    circs = reliableCircs( run_dirs, groups_file, rscript )
    lin = linBksCount( bundles, circs, rscript )
    combineRuns( run_dirs, lin.collect(sort: true), groups_file, rscript )
  }

  // when all the samples are done, make one report from their 'samples' directories
  if(params.multiqc) {
    // and the two tables of the circRNA sections (absent if no circRNA method ran)
    circ_tables = runCCP2.out[0]
      .flatMap { id, meta, vars, err, log, circ, lin, stats, samples ->
        [ circ.resolve('circrna_analyze/counts/bks.counts.union.csv'),
          stats.resolve('read_stats_collect/processing_and_mapped_read_counts.csv') ] }
      .filter { it.exists() }
      .collect(sort: true)
      .ifEmpty([])
    multiQC( runCCP2.out[0].map { it.last() }.collect(sort: true),
             circ_tables,
             file("${projectDir}/../config/multiqc_config.yaml", checkIfExists: true),
             file("${projectDir}/python/multiqc_circ.py", checkIfExists: true) )
  }
 
}

// every sample name of meta.csv must be a lane in the groups file
def checkGroups(groups_file, meta_file) {
  def lanes = groups_file.splitCsv(header: true).collect { it.values()[0]?.trim() }
  def samples = meta_file.splitCsv(header: true).collect { it.sample?.trim() }.unique()
  def missing = samples - lanes
  if(missing) {
    error "--groups ${groups_file}: missing sample(s) of the meta file: ${missing.join(', ')}"
  }
  def extra = lanes - samples
  if(extra) {
    log.warn "--groups ${groups_file}: not in the meta file, ignored: ${extra.join(', ')}"
  }
}
