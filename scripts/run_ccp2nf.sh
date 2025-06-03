#!/bin/bash

## This script allow to run CirComPara2 using the Nextflow wrapper

NFX_HOME=/absolute/path/to/the/nextflow/dir
CCP2NF_HOME=/absolute/path/to/ccp2_nf
VARS=$(pwd)/vars.py

$NFX_HOME/nextflow run $CCP2NF_HOME/scripts/main.nf --metafile=meta.csv --varsfile=$VARS -resume

## you may install MultiQC and run it at the end of the CirComPara2 analysis
#source ~/miniconda3/bin/activate
#ls | grep -E "^S|^H" > dirpaths.txt
#multiqc --outdir multiQC_out --fullnames --file-list dirpaths.txt --dirs
