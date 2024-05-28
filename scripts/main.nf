include { writeMeta; copyVars; runCCP2; addLinMapsToVars } from './tasks.nf'

workflow {
  
  params.metafile   = "meta.csv"
  params.varsfile   = "vars.py"
  params.linmaps   = null
  params.ccp2params = '-j2'
  //params.metafile   = "/sharedfs01/enrico/ccp2_nf/data/meta.csv"
  //params.varsfile   = "/sharedfs01/enrico/ccp2_nf/data/vars.py"
  //params.linmaps   = "/sharedfs01/enrico/ccp2_nf/data/linmaps.csv"
  
  // split the original meta.csv file into pairs of FASTQ files for each sample
  meta2split =  Channel
                .fromPath(params.metafile)
                .splitCsv(header: true, sep: ",", strip: true)
                .map { row -> tuple(row.sample, row.file, row.adapter) }
                .groupTuple( by: [0, 2] )

  // generate one meta.csv file per sample
  writeMeta( meta2split )
  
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
 
}
