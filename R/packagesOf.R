#' @rdname packagesOf.Globals
#' @export
packagesOf <- function(...) UseMethod("packagesOf")

#' Identify the packages of the globals
#'
#' @param globals A Globals object.
#' @param \ldots Not used.
#'
#' @return Returns a character vector of package names.
#'
#' @export
packagesOf.Globals <- function(globals, ...) {
  ## Scan 'globals' for which packages they are from.  This information is
  ## in the name of the environment as given by the 'where' attribute with
  ## a fallback to the global object.
  
  where <- attr(globals, "where")
  pkgs <- rep(NA_character_, times = length(globals))
  extra_pkgs <- character(0L)
  for (kk in seq_along(globals)) {
    obj <- globals[[kk]]

    ## S4 generic functions record their origin in the 'package' attribute
    if (is.function(obj) && !is.null(attr(obj, "generic", exact = TRUE))) {
      pkg <- attr(obj, "package", exact = TRUE)
      if (!is.null(pkg) && nzchar(pkg)) {
        pkgs[kk] <- pkg
        next
      }
    }

    env <- environment_of(obj)

    ## If not found, it could be an object in a package without a closure
    if (identical(env, emptyenv())) {
      w <- where[[kk]]
      if (is.environment(w)) {
        pkg <- environmentName(w)
        if (grepl("^package:", pkg)) pkg <- sub("^package:", "", pkg)
      } else {
        pkg <- environmentName(env)
      }
    } else {
      pkg <- environmentName(env)
    }

    pkgs[kk] <- pkg

    ## S4 (and optionally S3) objects record the package defining the
    ## class in the 'package' attribute of the 'class' attribute.
    ## S7 objects inherit from "S7_object" and encode the defining
    ## package(s) as "<pkg>::<Class>" prefixes in their class vector.
    if (is.object(obj)) {
      cls <- oldClass(obj)
      class_pkg <- attr(cls, "package", exact = TRUE)
      if (is.character(class_pkg)) {
        class_pkg <- class_pkg[!is.na(class_pkg) & nzchar(class_pkg)]
        if (length(class_pkg) > 0L) {
          extra_pkgs <- c(extra_pkgs, class_pkg)
        }
      }
      if (inherits(obj, "S7_object")) {
        s7_pkgs <- grep("::", cls, fixed = TRUE, value = TRUE)
        if (length(s7_pkgs) > 0L) {
          s7_pkgs <- sub("::.*$", "", s7_pkgs)
          s7_pkgs <- s7_pkgs[nzchar(s7_pkgs)]
        }
        extra_pkgs <- c(extra_pkgs, "S7", s7_pkgs)
      }
    }
  }
  pkgs <- c(pkgs, extra_pkgs)

  ## Drop "missing" packages, e.g. globals in globalenv().
  pkgs <- pkgs[nzchar(pkgs)]

  ## Drop global environment
  pkgs <- pkgs[pkgs != "R_GlobalEnv"]

  ## Keep only names matching loaded namespaces
  pkgs <- intersect(pkgs, loadedNamespaces())

  ## Packages to be loaded
  pkgs <- unique(pkgs)

  ## Sanity check
  stop_if_not(all(nzchar(pkgs)))

  pkgs
} # packagesOf()

