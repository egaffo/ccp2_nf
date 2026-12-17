nextflow.enable.dsl = 2

/*
  Pipeline: (R1 + R2) -> CONCAT (stream) -> fastp (SE via STDIN)
  Output: <sample>.se.trimmed.fastq.gz + report HTML/JSON in --outdir
  samplesheet.csv format:
  sample,fastq_1,fastq_2
  S1,/path/S1_R1.fastq.gz,/path/S1_R2.fastq.gz
  S2,/path/S2_R1.fastq.gz,/path/S2_R2.fastq.gz
*/

params.samplesheet = null
params.outdir      = "results"
params.fastp_opts  = ""   // opzionale: extra flag (es. "-q 20 -l 30")

process CONCAT_AND_FASTP_SE {
    tag { meta.id }
    //cpus 4
    //memory '4 GB'
    // contiene fastp, gzip/zcat
    //container 'quay.io/biocontainers/fastp:0.23.4--h5f740d0_0'

    publishDir params.outdir, mode: 'move', overwrite: true

    input:
    tuple val(meta), path(r1), path(r2)

    output:
    // fastq single-end finale e report fastp
    path("${meta.id}.se.trimmed.fastq.gz"), emit: fastq
    path("${meta.id}.fastp.html"),  emit: html
    path("${meta.id}.fastp.json"),  emit: json

    script:
    def extra = params.fastp_opts ? params.fastp_opts : ""
    """
    set -euo pipefail

    # Concatenazione in streaming (R1 poi R2) -> fastp legge da STDIN
    # gzip -cd crea uno stream non compresso; fastp comprime in base all'estensione .gz
    #cat ${r1} ${r2} 
    gzip -cd ${r1} ${r2} \
    | fastp --stdin \
            -o ${meta.id}.se.trimmed.fastq.gz \
            --thread ${task.cpus} \
            -h ${meta.id}.fastp.html \
            -j ${meta.id}.fastp.json \
            ${extra}
    """
}

workflow {
    if ( !params.samplesheet )
        error "Devi fornire --samplesheet (CSV con colonne: sample,fastq_1,fastq_2)"

    // Legge la tabella e costruisce le tuple (meta, R1, R2)
    def pairs_ch = Channel
        .fromPath(params.samplesheet)
        .splitCsv(header: true)
        .map { row ->
          // Controllo campi obbligatori
          if( !row.sample || !row.fastq_1 || !row.fastq_2 ) {
              throw new IllegalArgumentException(
                "Riga non valida nel samplesheet: servono colonne sample,fastq_1,fastq_2"
              )
          }
          def meta = [ id: row.sample as String ]
          tuple( meta, file(row.fastq_1), file(row.fastq_2) )
      }
      .ifEmpty { error "Samplesheet vuota o non leggibile: ${params.samplesheet}" }

    /*
      === Esecuzione ===
    */
    def results = CONCAT_AND_FASTP_SE(pairs_ch)

    /*
      === Logging output finale ===
      Il processo emette 3 file per campione; qui logghiamo il .se.trimmed.fastq.gz
    
    results
      .filter { fq, html, json -> fq.name.endsWith('.se.trimmed.fastq.gz') }
      .view { fq, html, json -> "OUTPUT: ${fq}" }
    */
    results.fastq.view()
}

