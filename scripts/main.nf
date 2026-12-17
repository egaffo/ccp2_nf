include { writeMeta; copyVars; runCCP2; addLinMapsToVars; multiQC } from './tasks.nf'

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

  // when all the samples are done, make one report from their 'samples' directories
  if(params.multiqc) {
    multiQC( runCCP2.out[0].map { it.last() }.collect(sort: true),
             file("${projectDir}/../config/multiqc_config.yaml", checkIfExists: true) )
  }
 
}
