/*
 * Module: fastp processing per mate + subworkflow to process PE reads separately
 */

process FASTP_MATE {
    tag "${sample_id}:${mate_label}"

    publishDir params.outdir ?: "results/fastp", mode: 'move', overwrite: true

    label 'fastp'  // so you can target resources via withLabel: 'fastp'

    input:
    tuple val(sample_id), val(mate_label), path(read_in)

    output:
    tuple val(sample_id), val(mate_label), path("${sample_id}_${mate_label}.fastp.fastq.gz"), path("${sample_id}_${mate_label}.fastp.json"), path("${sample_id}_${mate_label}.fastp.html")

    when:
    read_in

    script:
    """
    fastp \
      -i ${read_in} \
      -o ${sample_id}_${mate_label}.fastp.fastq.gz \
      -j ${sample_id}_${mate_label}.fastp.json \
      -h ${sample_id}_${mate_label}.fastp.html \
      --thread ${task.cpus} \
      ${params.fastp_opts}
    """
}

