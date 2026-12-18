#!/usr/bin/env Rscript
## Combine the CirComPara2 runs of a project with ccp2tools (run by main.nf in
## the CirComPara2 container).
##
##   ccp2_combine.R reliable --runs DIR... --groups CSV|NA --min_methods N
##                           --min_reads N --out FILE
##       reliable circRNA IDs of the project, one per line
##   ccp2_combine.R linbks --run DIR --circs FILE --out FILE
##       linear backsplice counts, in one run (lane), of the circRNAs in FILE
##       that the run did not count itself, in the format ccp2tools recycles
##   ccp2_combine.R combine --runs DIR... --linbks DIR... --groups CSV|NA
##                          --min_methods N --min_reads N --cpus N --out FILE
##       the combine_ccp2_runs() list, with all the linear backsplice counts
##       taken from the stored files (none counted here)
##
## The library strandedness is taken from vars.py as CirComPara2 does.

suppressPackageStartupMessages({
  library(data.table)
  library(ccp2tools)
})

## ---- command line --------------------------------------------------------
parse_args <- function(x) {
  cmd <- x[1]
  x <- x[-1]
  a <- list()
  key <- NULL
  for (v in x) {
    if (startsWith(v, "--")) {
      key <- sub("^--", "", v)
      a[[key]] <- character()
    } else {
      if (is.null(key)) stop("unexpected argument: ", v, call. = FALSE)
      a[[key]] <- c(a[[key]], v)
    }
  }
  list(cmd = cmd, a = a)
}

need <- function(a, k) {
  if (!length(a[[k]])) stop("missing --", k, call. = FALSE)
  a[[k]]
}

need_int <- function(a, k) {
  v <- suppressWarnings(as.integer(need(a, k)))
  if (length(v) != 1 || is.na(v)) stop("--", k, " must be an integer, not '",
                                       paste(a[[k]], collapse = " "), "'",
                                       call. = FALSE)
  v
}

read_groups <- function(f) {
  ## no groups: none given, or an empty file (config/NO_GROUPS)
  if (is.null(f) || identical(f, "NA") || !nzchar(f) || file.size(f) == 0)
    return(NULL)
  g <- fread(f, colClasses = "character")
  if (ncol(g) < 2) stop("the groups file needs two columns: lane, sample",
                        call. = FALSE)
  data.frame(sample = g[[2]], row.names = g[[1]])
}

## ---- strandedness, as CirComPara2 (circrna_linear_expression.py) ----------
vars_value <- function(lines, name) {
  l <- grep(paste0("^\\s*", name, "\\s*="), lines, value = TRUE)
  if (!length(l)) return(NULL)
  v <- sub("^[^=]*=\\s*", "", l[length(l)])
  gsub("^\\s*['\"]|['\"]\\s*(#.*)?$", "", v)
}

strand_specific_from_vars <- function(vars_file) {
  lines <- readLines(vars_file, warn = FALSE)
  lines <- lines[!grepl("^\\s*#", lines)]
  s <- vars_value(lines, "LIB_STRANDNESS")
  if (is.null(s)) {
    h <- vars_value(lines, "HISAT2_EXTRA_PARAMS")
    m <- regmatches(h, regexec("--rna-strandness[[:space:]=]+([FR]{1,2})\\b",
                               if (is.null(h)) "" else h))[[1]]
    s <- if (length(m) == 2) m[2] else ""
  }
  codes <- c(" " = 0L, "F" = 1L, "FR" = 1L, "R" = 2L, "RF" = 2L)
  key <- if (nzchar(s)) s else " "
  if (!key %in% names(codes))
    stop("unknown library strandness '", s, "' in ", vars_file, call. = FALSE)
  codes[[key]]
}

## the counts CirComPara2 stored in a run
own_counts_file <- function(run) {
  f <- dir(run, pattern = "^bks_lin_frag_counts\\.csv(\\.gz)?$",
           full.names = TRUE, recursive = TRUE)
  if (length(f) > 1) stop("more than one stored count file in ", run,
                          call. = FALSE)
  f
}

## stop if the runs stored their counts with another strandedness: they
## would not be recycled, and the combine would count them all again
check_stored_strandedness <- function(runs, strand_specific) {
  for (r in runs) {
    f <- own_counts_file(r)
    if (!length(f)) next
    s <- unique(fread(f, select = "strand_specific")$strand_specific)
    if (length(s) && any(s != strand_specific))
      stop("run ", basename(r), " stored its counts with strand_specific = ",
           paste(s, collapse = ","), ", vars.py gives ", strand_specific,
           call. = FALSE)
  }
}

## ---- subcommands ---------------------------------------------------------
cmd_reliable <- function(a) {
  runs <- need(a, "runs")
  res <- combine_ccp2_runs(runs, merge_lin_bks = FALSE, merge_lin = FALSE,
                           gtf_file = NULL,
                           min_methods = need_int(a, "min_methods"),
                           min_reads = need_int(a, "min_reads"),
                           groups = read_groups(a$groups), progress = FALSE)
  ids <- res$circ_read_count_mt$circ_id
  writeLines(as.character(ids), need(a, "out"))
  message(length(ids), " reliable circRNAs")
}

## header only (fwrite() of an empty table does not write a valid .gz)
empty_counts <- function(out) {
  con <- if (grepl("\\.gz$", out)) gzfile(out, "w") else file(out, "w")
  writeLines(paste(c("sample_id", "circ_id", "lin_start", "lin_end",
                     "lin_any", "method", "strand_specific",
                     "count_unspliced"), collapse = ","), con)
  close(con)
}

cmd_linbks <- function(a) {
  run <- need(a, "run")
  out <- need(a, "out")
  ss <- strand_specific_from_vars(file.path(run, "vars.py"))
  check_stored_strandedness(run, ss)
  ids <- readLines(need(a, "circs"))
  ids <- ids[nzchar(ids)]
  bam <- dir(run, pattern = "_hisat2\\.bam$", full.names = TRUE,
             recursive = TRUE)
  if (length(bam) != 1) stop("expected one HISAT2 BAM file in ", run,
                             ", found ", length(bam), call. = FALSE)
  lane <- sub("_hisat2\\.bam$", "", basename(bam))
  ## pairs already stored by CirComPara2 for this lane
  own <- own_counts_file(run)
  if (length(own) && length(ids)) {
    st <- fread(own, colClasses = list(character = c("sample_id", "circ_id")))
    st <- st[sample_id == lane & strand_specific == ss]
    done <- if (nrow(st)) ccp2tools:::.lin_key(st$circ_id, ss) else character()
    ids <- ids[!ccp2tools:::.lin_key(ids, ss) %in% done]
  }
  message("lane ", lane, ": counting ", length(ids), " circRNAs")
  if (!length(ids)) {
    empty_counts(out)
  } else {
    write_lin_bks_counts(ids, stats::setNames(bam, lane), out_file = out,
                         strand_specific = ss, cpus = 1L, progress = FALSE,
                         scheduler = "serial")
  }
}

cmd_combine <- function(a) {
  runs <- need(a, "runs")
  linbks <- a$linbks
  groups <- read_groups(a$groups)
  ss <- strand_specific_from_vars(file.path(runs[1], "vars.py"))
  check_stored_strandedness(runs, ss)
  cpus <- if (length(a$cpus)) need_int(a, "cpus") else 1L
  settings <- list(min_methods = need_int(a, "min_methods"),
                   min_reads = need_int(a, "min_reads"),
                   strand_specific = ss, groups = groups)
  res <- combine_ccp2_runs(runs, merge_lin_bks = FALSE,
                           min_methods = settings$min_methods,
                           min_reads = settings$min_reads,
                           strand_specific = ss, groups = groups,
                           cpus = cpus, progress = FALSE)
  ## all the pairs must be found stored: catch the "counting the other N"
  ## message of compute_lin_bks_counts()
  counted <- NA_integer_
  if (nrow(res$circ_read_count_mt) == 0) {
    ## no reliable circRNA: empty linear matrix with the same samples, as
    ## combine_ccp2_runs() gives with merge_lin_bks = TRUE
    res$lin_read_count_mt <- data.table::copy(res$circ_read_count_mt)
  } else res <- withCallingHandlers(
    add_lin_bks_counts(res, c(runs, linbks), strand_specific = ss,
                       groups = groups, recycle = TRUE, cpus = cpus,
                       progress = FALSE, scheduler = if (cpus > 1L) "multicore" else "serial"),
    message = function(m) {
      n <- regmatches(conditionMessage(m),
                      regexec("counting the other ([0-9]+)",
                              conditionMessage(m)))[[1]]
      if (length(n) == 2) counted <<- as.integer(n[2])
    })
  if (!is.na(counted) && counted > 0)
    warning(counted, " circRNA x lane counts were not stored and were ",
            "counted from the BAM files", call. = FALSE)
  attr(res, "ccp2_nf_combine") <-
    c(settings, list(ccp2tools = as.character(packageVersion("ccp2tools")),
                     runs = basename(runs), date = format(Sys.time())))
  saveRDS(res, need(a, "out"))
}

p <- parse_args(commandArgs(trailingOnly = TRUE))
switch(p$cmd,
       reliable = cmd_reliable(p$a),
       linbks = cmd_linbks(p$a),
       combine = cmd_combine(p$a),
       stop("unknown command: ", p$cmd, call. = FALSE))
