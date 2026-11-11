# Run a standalone script as a step of the targets pipeline (_targets.R).
#
# Figure scripts stay ordinary scripts (easy to open and restyle); the pipeline only decides when
# they run. A script target depends on:
#   - the script file itself (a file target), so editing the script reruns it;
#   - the upstream targets passed in `...`, which are the files the script reads from disk, so new
#     results redraw the figures;
# and returns the files it writes, so a deleted or overwritten figure gets rebuilt.

run_r_script <- function(script, outputs, ..., args = character(0)) {
  status <- system2(file.path(R.home("bin"), "Rscript"), c(shQuote(script), args),
                    stdout = FALSE, stderr = "")
  if (!identical(status, 0L)) stop(script, " failed with exit status ", status)
  missing <- outputs[!file.exists(outputs)]
  if (length(missing)) stop(script, " did not write: ", paste(missing, collapse = ", "))
  outputs
}
