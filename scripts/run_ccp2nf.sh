#!/bin/bash

## Run CirComPara2 with the Nextflow wrapper. The results are in CCP2_out, the
## MultiQC report in multiQC_out.
## Copy this file into the project directory, with meta.csv, vars.py and
## nextflow.config, and run it from there: ./run_ccp2nf.sh
## To continue a stopped run, or after adding samples to meta.csv, run it again.

## Where ccp2_nf is: set CCP2NF_HOME in your environment (e.g. in ~/.bashrc)
## or write the path here
CCP2NF_HOME=${CCP2NF_HOME:-/path/to/ccp2_nf}
## Nextflow: $NEXTFLOW if set, else $CCP2NF_HOME/tools/nextflow if present,
## else nextflow from the PATH
if [ -z "$NEXTFLOW" ]; then
    if [ -x "$CCP2NF_HOME/tools/nextflow" ]; then
        NEXTFLOW=$CCP2NF_HOME/tools/nextflow
    else
        NEXTFLOW=nextflow
    fi
fi
if [ ! -f "$CCP2NF_HOME/scripts/main.nf" ]; then
    echo "ccp2_nf not found in CCP2NF_HOME=$CCP2NF_HOME: set CCP2NF_HOME" >&2
    exit 1
fi

VARS=$(pwd)/vars.py

## single-end samples: add --libtype=se
## no MultiQC report: add --multiqc=false
## samples in more than one lane: add --groups=lanes.csv (columns lane,sample)
## do not combine the samples (CCP2_combined): add --combine=false
"$NEXTFLOW" run "$CCP2NF_HOME/scripts/main.nf" --metafile=meta.csv --varsfile="$VARS" -resume
