library(globals)

message("*** packagesOf() ...")

message("- packagesOf() identifies package of an S4 generic function ...")

## Emulate an S4 generic function (to avoid additional dependencies)
fcn <- function(x) NULL
attr(fcn, "generic") <- structure("fcn", package = "utils")
attr(fcn, "package") <- "utils"

globals <- as.Globals(list(fcn = fcn))
pkgs <- packagesOf(globals)
print(pkgs)
stopifnot("utils" %in% pkgs)

message("- packagesOf() identifies package of an S4 object ...")

## Emulate an S4 object (to avoid additional dependencies)
setClass("GlobalsTestS4", representation(x = "numeric"))

obj <- new("GlobalsTestS4", x = 1)
stopifnot(isS4(obj))
class(obj) <- structure("GlobalsTestS4", package = "utils")

globals <- as.Globals(list(obj = obj))
pkgs <- packagesOf(globals)
print(pkgs)
stopifnot("utils" %in% pkgs)

message("- packagesOf() identifies package of an S3 object with 'package' class attribute ...")

obj <- structure(list(x = 1), class = structure("GlobalsTestS3", package = "utils"))
stopifnot(!isS4(obj))
globals <- as.Globals(list(obj = obj))
pkgs <- packagesOf(globals)
print(pkgs)
stopifnot("utils" %in% pkgs)

## Also verify non-character / NA / empty 'package' attributes are ignored safely
for (bad_pkg in list(NA_character_, "", 123L, c(NA_character_, ""))) {
  obj <- structure(list(x = 1), class = structure("GlobalsTestS3Bad", package = bad_pkg))
  pkgs <- packagesOf(as.Globals(list(obj = obj)))
  stopifnot(length(pkgs) == 0L)
}

## Also verify a Globals object itself is detected as belonging to 'globals'
g <- as.Globals(list(a = 1))
pkgs <- packagesOf(as.Globals(list(g = g)))
print(pkgs)
stopifnot("globals" %in% pkgs)

message("- packagesOf() identifies package(s) of an S7 object ...")

## Emulate an S7 object (to avoid depending on the S7 package)
obj <- structure(list(x = 1), class = c("utils::GlobalsTestS7", "S7_object"))
pkgs <- packagesOf(as.Globals(list(obj = obj)))
print(pkgs)
stopifnot("utils" %in% pkgs)

## Multi-package S7 inheritance
obj <- structure(list(x = 1), class = c("stats::ChildS7", "utils::ParentS7", "S7_object"))
pkgs <- packagesOf(as.Globals(list(obj = obj)))
print(pkgs)
stopifnot(all(c("stats", "utils") %in% pkgs))

## S7 object defined outside a package (no '::' prefix)
obj <- structure(list(x = 1), class = c("LocalS7", "S7_object"))
pkgs <- packagesOf(as.Globals(list(obj = obj)))
print(pkgs)
stopifnot(!any(c("utils", "stats") %in% pkgs))

message("- packagesOf() identifies package(s) of an R6 object ...")

## Emulate an R6 object (to avoid depending on the R6 package)
r6_object <- function(parent, super = NULL) {
  obj <- new.env(parent = emptyenv())
  enclos <- new.env(parent = parent)
  enclos[["self"]] <- obj
  if (!is.null(super)) enclos[["super"]] <- super
  obj[[".__enclos_env__"]] <- enclos
  class(obj) <- c("GlobalsTestR6", "R6")
  obj
}

## Emulate the 'super' environment of an R6 object
r6_super <- function(parent, super = NULL) {
  env <- r6_object(parent, super = super)
  attr(env, "class") <- NULL
  env
}

ns_utils <- asNamespace("utils")
ns_stats <- asNamespace("stats")
ns_tools <- asNamespace("tools")

## R6 class defined in a package
obj <- r6_object(ns_utils)
pkgs <- packagesOf(as.Globals(list(obj = obj)))
print(pkgs)
stopifnot(
  "utils" %in% pkgs,
  ("R6" %in% pkgs) == ("R6" %in% loadedNamespaces())
)

## R6 class defined in a local environment of a package, which is also
## what non-portable R6 classes with private members look like
obj <- r6_object(new.env(parent = ns_utils))
pkgs <- packagesOf(as.Globals(list(obj = obj)))
print(pkgs)
stopifnot("utils" %in% pkgs)

## Multi-package R6 inheritance
obj <- r6_object(ns_stats, super = r6_super(ns_utils, super = r6_super(ns_tools)))
pkgs <- packagesOf(as.Globals(list(obj = obj)))
print(pkgs)
stopifnot(all(c("stats", "utils", "tools") %in% pkgs))

## R6 class defined outside a package, but inheriting from one in a package
obj <- r6_object(globalenv(), super = r6_super(ns_utils))
pkgs <- packagesOf(as.Globals(list(obj = obj)))
print(pkgs)
stopifnot("utils" %in% pkgs)

## R6 class defined outside a package
obj <- r6_object(globalenv())
pkgs <- packagesOf(as.Globals(list(obj = obj)))
print(pkgs)
stopifnot(length(setdiff(pkgs, "R6")) == 0L)

## Malformed R6 objects are ignored safely
obj_a <- structure(new.env(parent = emptyenv()), class = c("Bad", "R6"))
obj_b <- structure(new.env(parent = emptyenv()), class = c("Bad", "R6"))
obj_b[[".__enclos_env__"]] <- 42
obj_c <- structure(list(x = 1), class = c("Bad", "R6"))
for (obj in list(obj_a, obj_b, obj_c)) {
  pkgs <- packagesOf(as.Globals(list(obj = obj)))
  stopifnot(length(setdiff(pkgs, "R6")) == 0L)
}

message("*** packagesOf() ... DONE")
