#!/usr/bin/env nextflow
nextflow.enable.dsl=2

//include { fastp_pe_separate } from './modules/fastp_separate.nf'

params.reads  = params.reads ?: 'reads/*_{1,2}_001.fastq.gz'
params.outdir = params.outdir ?: 'results/fastp'
params.fastp_opts = ''

/*
 * Subworkflow: takes PE reads and runs FASTP_MATE separately on R1 and R2
 *
 * Input channel shape:
 *   tuple val(sample_id), path([r1, r2])
 *
 * Output channel shape:
 *   tuple val(sample_id), path(r1_out), path(r2_out),
 *         path(r1_json), path(r2_json),
 *         path(r1_html), path(r2_html)
 */
include {FASTP_MATE as FASTP_MATE_R1} from './modules/fastpMate.nf'
include {FASTP_MATE as FASTP_MATE_R2} from './modules/fastpMate.nf'

workflow FASTP_PE_SEPARATE {

    take:
    read_pairs_ch

    main:
    // Split into two channels with mate labels
    ch_r1 = read_pairs_ch.map { sid, reads -> tuple(sid, 'R1', reads[0]) }
    ch_r2 = read_pairs_ch.map { sid, reads -> tuple(sid, 'R2', reads[1]) }

    // Process R1 and R2 independently
    r1_proc = FASTP_MATE_R1(ch_r1)
    r2_proc = FASTP_MATE_R2(ch_r2)

    // Join outputs by sample_id
    // r1_proc emits: tuple sid, 'R1', r1_out, r1_json, r1_html
    // r2_proc emits: tuple sid, 'R2', r2_out, r2_json, r2_html
    joined = r1_proc
        .join(r2_proc)
        .map { r1_t, r2_t ->
            def (sid1, mate1, r1_out, r1_json, r1_html) = r1_t
            def (sid2, mate2, r2_out, r2_json, r2_html) = r2_t
            assert sid1 == sid2 : "Mismatched sample IDs in join: ${sid1} vs ${sid2}"
            tuple(sid1, r1_out, r2_out, r1_json, r2_json, r1_html, r2_html)
        }

    emit:
    joined
}

/*
* MAIN WORKFLOW
*/

workflow {
    Channel
        .fromFilePairs( params.reads, flat: false )
        .set { read_pairs }

    // Apply subworkflow
    result = FASTP_PE_SEPARATE(read_pairs)

    // Sink (print or do downstream)
    result.view { sid, r1_out, r2_out, r1_json, r2_json, r1_html, r2_html ->
        "DONE ${sid}\n - ${r1_out}\n - ${r2_out}\n - ${r1_json}\n - ${r2_json}\n - ${r1_html}\n - ${r2_html}"
    }
}

