#!/usr/bin/env python3
"""MultiQC sections for the circRNA results of CirComPara2 runs.

Usage: multiqc_circ.py OUTDIR RESULTS_DIR [RESULTS_DIR ...]

Searches each RESULTS_DIR, at any depth, for the two tables of CirComPara2
runs below (by file name) and writes two MultiQC custom content files in
OUTDIR:

- ccp2_circ_methods_mqc.json: circRNAs of each sample by the number of
  methods that detected them (circular_expression/circrna_analyze/counts/
  bks.counts.union.csv);
- ccp2_bks_reads_mqc.json: backsplice reads of each sample, one plot per
  method (read_statistics/read_stats_collect/
  processing_and_mapped_read_counts.csv).

A run without the files (e.g. no circRNA method run) is skipped. Only the
Python standard library is used, so it runs in the MultiQC container.
"""

import csv
import json
import os
import sys

UNION = os.path.join("circular_expression", "circrna_analyze", "counts",
                     "bks.counts.union.csv")
READ_STATS = os.path.join("read_statistics", "read_stats_collect",
                          "processing_and_mapped_read_counts.csv")

## columns of processing_and_mapped_read_counts.csv that are not methods
NOT_METHODS = {"Sample", "Raw reads", "Clean reads", "Dropped",
               "Linearly unmapped", "Linearly mapped",
               ## segemehl's candidate reads, before CIRCexplorer2 filters them
               "testrealign"}

## method names in processing_and_mapped_read_counts.csv
METHOD_NAMES = {"ce2bwa": "CIRCexplorer2 (BWA)",
                "ce2seg": "CIRCexplorer2 (segemehl)",
                "ce2star": "CIRCexplorer2 (STAR)",
                "ce2th": "CIRCexplorer2 (TopHat2)",
                "ciri": "CIRI2",
                "dcc": "DCC",
                "fc": "find_circ",
                "cfinder": "circRNA_finder"}


def find_files(roots, rel_path):
    """Files under the roots with the name of rel_path, sorted."""
    name = os.path.basename(rel_path)
    found = []
    for root in roots:
        for d, _, files in os.walk(root, followlinks=True):
            if name in files:
                found.append(os.path.join(d, name))
    return sorted(found)


def to_int(value):
    """Integer of a table cell; None when empty or NA."""
    try:
        return int(float(value))
    except (TypeError, ValueError):
        return None


def methods_agreement(roots):
    """{sample: {n_methods: circRNAs}} and the largest number of methods."""
    data = {}
    for path in find_files(roots, UNION):
        with open(path, newline="") as f:
            seen = set()
            for row in csv.DictReader(f, delimiter="\t"):
                key = (row["sample_id"], row["chr"], row["start"],
                       row["end"], row["strand"])
                n = to_int(row["n_methods"])
                if key in seen or n is None:
                    continue
                seen.add(key)
                counts = data.setdefault(row["sample_id"], {})
                counts[n] = counts.get(n, 0) + 1
    max_n = max((n for c in data.values() for n in c), default=0)
    return data, max_n


def bks_reads(roots):
    """{method column: {sample: backsplice reads}} and all the samples.

    A run without backsplice reads has no method columns: its sample gets 0
    reads for every method of the other runs."""
    data = {}
    samples = set()
    for path in find_files(roots, READ_STATS):
        with open(path, newline="") as f:
            for row in csv.DictReader(f, delimiter="\t"):
                samples.add(row["Sample"])
                for col, value in row.items():
                    n = to_int(value)
                    if col in NOT_METHODS or n is None:
                        continue
                    data.setdefault(col, {})[row["Sample"]] = n
    for counts in data.values():
        for s in samples - set(counts):
            counts[s] = 0
    return data, samples


def write_json(path, content):
    with open(path, "w") as f:
        json.dump(content, f, indent=1)


def main(argv):
    if len(argv) < 3:
        sys.exit(__doc__)
    outdir, roots = argv[1], argv[2:]
    os.makedirs(outdir, exist_ok=True)

    agreement, max_n = methods_agreement(roots)
    reads, samples = bks_reads(roots)
    ## the samples without circRNAs: 0 circRNAs
    if agreement:
        for s in samples - set(agreement):
            agreement[s] = {1: 0}
    if agreement:
        cats = {}
        for n in range(1, max_n + 1):
            cats[str(n)] = {"name": "%d method%s" % (n, "" if n == 1 else "s")}
        write_json(os.path.join(outdir, "ccp2_circ_methods_mqc.json"), {
            "id": "ccp2_circ_methods",
            "section_name": "8. circRNAs by number of methods",
            "description": "The circRNAs of each sample, by how many circRNA "
                           "methods detected them. With the default "
                           "settings, CirComPara2 keeps as reliable the "
                           "circRNAs of 2 or more methods.",
            "plot_type": "bargraph",
            "pconfig": {"id": "ccp2_circ_methods_plot",
                        "title": "CirComPara2: circRNAs by number of methods",
                        "ylab": "circRNAs",
                        "cpswitch_counts_label": "circRNAs"},
            "categories": cats,
            "data": {s: {str(n): c[n] for n in sorted(c)}
                     for s, c in sorted(agreement.items())},
        })

    if reads:
        ## known methods in a fixed order, then any other column
        cols = [c for c in METHOD_NAMES if c in reads]
        cols += sorted(c for c in reads if c not in METHOD_NAMES)
        labels = [METHOD_NAMES.get(c, c) for c in cols]
        write_json(os.path.join(outdir, "ccp2_bks_reads_mqc.json"), {
            "id": "ccp2_bks_reads",
            "section_name": "9. Backsplice reads by method",
            "description": "The reads each circRNA method found across a "
                           "backsplice, in each sample (a read pair counts "
                           "once). Use the buttons to change method.",
            "plot_type": "bargraph",
            "pconfig": {"id": "ccp2_bks_reads_plot",
                        "title": "CirComPara2: backsplice reads by method",
                        "ylab": "Backsplice reads",
                        "cpswitch": False,
                        "data_labels": [{"name": l, "ylab": "Backsplice reads"}
                                        for l in labels]},
            "data": [{s: {"reads": reads[c][s]} for s in sorted(reads[c])}
                     for c in cols],
            "categories": [{"reads": {"name": "Backsplice reads"}}
                           for c in cols],
        })


if __name__ == "__main__":
    main(sys.argv)
