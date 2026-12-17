process writeMeta {
  
  debug false
  
  input:
    tuple val(sample_id), val(readPair), val(adapter)
    val libtype
  
  output:
    path "meta.csv", emit: meta
    tuple val(sample_id), val("${readPair[0]}"), val("${readPair[1]}"), emit: inputFiles
    tuple val(sample_id), path("meta.csv"), emit: sample_meta
  
  exec:
    metafile = task.workDir.resolve("meta.csv")
    
    //metafile.text = ["sample,file,adapter", 
    //                 "${sample_id},${readPair[0]},${adapter}", 
    //                 "${sample_id},${readPair[1]},${adapter}"].join("\n")
    metafileline = ["sample,file,adapter", 
                "${sample_id},${readPair[0]},${adapter}"]

    if(libtype == 'pe') {
        metafileline.add("${sample_id},${readPair[1]},${adapter}")
    }
    
    metafile.text = metafileline.join("\n")
}

process copyVars {

  debug false
  stageInMode 'copy'
  
  input:
    tuple val(sample_id), path(varsfile)
  
  output:
    tuple val(sample_id), path(varsfile), emit: sample_vars
  
  script:
  """ 
  """

}
process addLinMapsToVars {

  debug false
  stageInMode 'copy'
  
  input:
    path varsfile
    tuple val(sample_id), val(bamfile)
  
  output:
    //path "vars.py", emit: vars
    tuple val(sample_id), path("vars.py"), emit: sample_vars
  
  script:
  """ 
  echo "LINMAPS = '{\\"${sample_id}\\": \\"${bamfile}\\"}'" >> vars.py
  """

}

process readVars {
  
  debug false
  
  input:
    path varsfile
    
  output:
    path "vars.py", emit: vars
    
  /* TODO:
     scan the parameters from the vars.py file. The variables refering to files
     or directories, such as the genome indexes, genome FASTA, gene annotations, 
     etc., must be checked if they exist and passed as output files. In this way,
     they will be linked into the task's directory.
  */
  
  script:
  """
  echo "$varsfile"
  """
}

process runCCP2 {
  
  debug false
  //publishDir "$sample_id", mode: "move"
  publishDir(
    path: "CCP2_out",
    // hard links: no extra space, and -resume still finds the results in work/
    // (with "move" it runs all the samples again). CCP2_out and work/ must be on
    // the same disk
    mode: "link",
    saveAs: { filename -> "${sample_id}/${filename}" }
  )

  // copy meta.csv and vars.py files instead of using a symlink
  stageInMode 'copy'
  
  input:
    tuple val(sample_id), path(meta), path(vars)
    val ccp2params
    
  output:
    tuple val(sample_id),
            path(meta),
            path(vars),
            path("ccp2.err"),
            path("ccp2.log"),
            path("circular_expression"),
            path("linear_expression"),
            path("read_statistics"),
            path("samples")
            //path("dbs" optional: true)
    // versions and parameters of the run (not written by older CirComPara2)
    path("run_info"), optional: true, emit: run_info
  
  script:
    """
    circompara $ccp2params 2> ccp2.err > ccp2.log
    rm -r '?'
    """
    
}

// Report of all the samples, one section per CirComPara2 stage. The container,
// CPUs and memory are set here, so that also the projects with an older copy of
// nextflow.config can make the report. The nodes download the image from Docker
// Hub the first time.
process multiQC {

  debug false
  container 'multiqc/multiqc:v1.35'
  cpus 1
  memory '4 GB'
  // the results are complete also if the report fails
  errorStrategy 'ignore'
  publishDir path: "multiQC_out", mode: "copy", overwrite: true

  input:
    path(samples, stageAs: 'results/?/*')
    path config

  output:
    path "multiqc_report.html"
    path "multiqc_data"

  script:
    """
    export HOME=\$PWD
    multiqc -c $config --no-version-check --no-ansi --force --outdir . results
    """
}
