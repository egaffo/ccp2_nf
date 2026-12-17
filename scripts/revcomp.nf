#!/usr/bin/env nextflow

params.indir = "$baseDir/data"
params.pattern = "*R1_001.fastq.gz"
params.outdir = "revcomp_fastq"

process revcompfastq {
    tag "${fastq_in.simpleName}"
    container 'egaffo/circompara2:v0.2.0'

    publishDir params.outdir, mode: "move"

    input:
    path fastq_in

    output:
    path "${fastq_in.baseName}.revcomp.fastq.gz"

    script:
    """
    fastq_rev_comp.py -f ${fastq_in} \
        | gzip -c \
        > ${fastq_in.baseName}.revcomp.fastq.gz
    """
}

workflow {
    Channel
        .fromPath("${params.indir}/${params.pattern}")
        .ifEmpty { error "Nessun file FASTQ trovato" }
        .set { fastqs }


    revcompfastq(fastqs)
}


// nextflow.config


//process {
//    executor = 'slurm'
//    withName: revcompfastq {
//        container = 'egaffo/circompara2:dev'
//        cpus = 1
//        memory = '52 GB'
//        containerOptions = '-e PYTHONPATH=/circompara2/tools/lib/python2.7/site-packages/ -e PATH=$PATH:/circompara2/bin' 
//    }
//}
//
//docker {
//    enabled = true
//    fixOwnership = true
//    runOptions = '-u $(id -u):$(id -g) -v /sourcedatadir:/sourcedatadir -v /prjdir:/prjdir'
//}
//
//
//docker.enabled = true

