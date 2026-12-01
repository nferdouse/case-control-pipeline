packages <- trimws(readLines("r-packages.txt"))
packages <- packages[nzchar(packages) & !grepl("^#", packages)]
missing <- packages[!vapply(packages, requireNamespace, quietly=TRUE, FUN.VALUE=logical(1))]
if (length(missing)) install.packages(missing, repos="https://cloud.r-project.org")
