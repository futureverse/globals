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

message("*** packagesOf() ... DONE")
