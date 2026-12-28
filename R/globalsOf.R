#' Get all global objects of an expression
#'
#' @param expr An R expression.
#'
#' @param envir The environment from where to search for globals.
#'
#' @param \ldots Not used.
#'
#' @param method A character string specifying what type of search algorithm
#'        to use.
#'
#' @param tweak An optional function that takes an expression
#'        and returns a tweaked expression.
#'
#' @param locals Should globals part of any "local" environment of
#'        a function be included or not?
#'
#' @param substitute If TRUE, the expression is \code{substitute()}:ed,
#'        otherwise not.
#'
#' @param mustExist If TRUE, an error is thrown if the object of the
#'        identified global cannot be located.  Otherwise, the global
#'        is not returned.
#'
#' @param unlist If TRUE, a list of unique objects is returned.
#'        If FALSE, a list of \code{length(expr)} sublists.
#'
#' @param recursive If TRUE, found globals are searched for additional globals.
#'        For example, a closure (function) that exists outside a package
#'        namespace may contain additional globals. Similarly, a formula
#'        may depend on globals.
#'
#' @param skip (internal) A list of globals not to be searched for
#'        additional globals.  Ignored unless \code{recursive} is TRUE.
#'
#' @param ignore An optional character vector of names of globals to
#'        drop. These are excluded before they are searched for and the do
#'        not need to exist.
#'
#' @return \code{globalsOf()} returns a \link{Globals} object.
#'
#' @details
#' There are currently three strategies for identifying global objects.
#'
#' The \code{method = "ordered"} search method identifies globals such that
#' a global variable preceding a local variable with the same name
#' is not dropped (unlike the \code{"conservative"} method).
#'
#' The \code{method = "conservative"} search method tries to keep the number
#' of false positives to a minimum, i.e. the identified objects are
#' most likely true global objects.  At the same time, there is
#' a risk that some true globals are not identified (see example).
#' This search method returns the exact same result as the
#' \code{\link[codetools]{findGlobals}()} function of the
#' \pkg{codetools} package.
#'
#' The \code{method = "liberal"} search method tries to keep the
#' true-positive ratio as high as possible, i.e. the true globals
#' are most likely among the identified ones.  At the same time,
#' there is a risk that some false positives are also identified.
#'
#' The \code{method = "dfs"} search method identifies globals in
#' the abstract syntax tree (AST) using a depth-first search, which
#' better emulates how the R engine identifies global variables.
#'
#' With \code{recursive = TRUE}, globals part of locally defined
#' functions will also be found, otherwise not.
#'
#' @example incl/globalsOf.R
#'
#' @seealso
#' Internally, the \pkg{codetools} package is utilized for
#' code inspections.
#'
#' @aliases findGlobals
#' @export
globalsOf <- function(expr, envir = parent.frame(), ...,
                      method = c("ordered", "conservative", "liberal", "dfs"),
                      tweak = NULL,
                      locals = NA,
                      substitute = FALSE, mustExist = TRUE,
                      unlist = TRUE, recursive = TRUE,
                      skip = NULL, ignore = NULL) {
  if (missing(method)) method <- method[1]
  method <- match.arg(method, choices = c("ordered", "conservative", "liberal", "dfs"), several.ok = TRUE)

  if (is.na(locals)) locals <- getOption("globals.globalsOf.locals", TRUE)
  stop_if_not(is.logical(locals), length(locals) == 1L, !is.na(locals))

  if (substitute) expr <- substitute(expr)
  stop_if_not(is.null(skip) || is.list(skip))
  stop_if_not(is.null(ignore) || is.character(ignore))

  debug <- isTRUE(getOption("globals.debug"))
  if (debug) {
    methods <- sprintf("'%s'", method)
    if (length(method) > 1) methods <- sprintf("c(%s)", paste(methods, collapse = ", "))
    mdebugf_push("globalsOf(..., method = %s, mustExist = %s, unlist = %s, recursive = %s) ...", methods, mustExist, unlist, recursive)
    on.exit(mdebugf_pop("globalsOf(..., method = %s, mustExist = %s, unlist = %s, recursive = %s) ... done", methods, mustExist, unlist, recursive))
  }

  ## 1. Identify global variables (static code inspection)
  names <- findGlobals(expr, envir = envir, ..., method = method,
                       tweak = tweak, substitute = FALSE, unlist = unlist)
  if (debug) mdebugf("preliminary globals (by name): [%d] %s",
                     length(names), hpaste(sQuote(names)))

  ## Drop any globals to be ignored, e.g. because they are already known
  ## to exist in the environment where the expression will be evaluated
  if (!is.null(ignore) && length(names) > 0) {
    names <- setdiff(names, ignore)
    if (debug) mdebugf("globals (by name) after dropping ignored: [%d] %s",
                       length(names), hpaste(sQuote(names)))
  }

  ## 2. Locate them (run time)
  globals <- tryCatch({
    globalsByName(names, envir = envir, mustExist = mustExist)
  }, error = function(ex) {
    ## HACK: Tweak error message to also include the expression inspected.
    ## If fail to retrieve one or more variables, narrow in on the
    ## problematic ones.
    failed <- vapply(names, FUN.VALUE = NA, FUN = function(name) {
      res <- tryCatch({
         globalsByName(name, envir = envir, mustExist = mustExist)
      }, error = identity)
      inherits(res, "error")
    })
    failed <- names[failed]
    msg <- conditionMessage(ex)
    msg <- sprintf("Failed to get one or more globals that were identified via static code inspection (%s). Specifically, the %d globals %s give an error. The reason was: %s", hexpr(expr), length(failed), commaq(failed), msg) #nolint
    ex$message <- msg
    stop(ex)
  })

  if (debug) mdebugf("preliminary globals (by value): [%d] %s",
                     length(globals), hpaste(sQuote(names(globals))))

  is_formula <- function(x) is.call(x) && inherits(x, "formula")

  ## If a function or formula, drop any globals that are part of any of its
  ## local environments, e.g. 'a' in f <- local({ a <- 1; function() a })
  ## or 'constant' in f <- local({ constant <- 1; y ~ x + constant })
  if (!locals && (is.function(expr) || is_formula(expr)) && length(globals) > 0) {
    env <- environment_of(expr) ## the environment of the function or formula
    eenv <- emptyenv()
    genv <- globalenv()
    where <- attr(globals, "where", exact = TRUE)
    while (length(where) > 0 && !identical(env, eenv) && !identical(env, genv)) {
      ## Any 'where' for the current environment?
      keep <- !vapply(where, FUN.VALUE = FALSE, FUN = identical, env)
      where <- where[keep]
      env <- parent.env(env)
    }
    ## Anything to drop?
    if (length(where) != length(globals)) globals <- globals[names(where)]
  }

  ## 3. Among globals that are closures (functions) or formulas and that exist
  ##    outside of namespaces ("packages"), check for additional globals?
  if (recursive) {
    if (debug) mdebug_push("recursive scan of preliminary globals ...")

    ## Don't enter functions or formulas in namespaces / packages
    where <- attr(globals, "where", exact = TRUE)
    stop_if_not(length(where) == length(globals))
    where <- vapply(where, FUN = envname, FUN.VALUE = NA_character_,
                    USE.NAMES = FALSE)
    globals_t <- globals[!(where %in% loadedNamespaces())]

    if (debug) mdebugf("subset of globals to be scanned (not in loaded namespaces): [%d] %s", length(globals_t), hpaste(sQuote(names(globals_t)))) #nolint

    ## Enter only functions and formulas
    ## NOTE: This excludes functions "not found", but also primitives
    ##       not dropped above.
    is_scannable <- function(global) {
      typeof(global) == "closure" || is_formula(global)
    }
    keep <- vapply(globals_t, USE.NAMES = FALSE, FUN.VALUE = NA,
      FUN = is_scannable
    )
    globals_t <- globals_t[keep]

    if (length(globals_t) > 0) {
      if (debug) mdebugf("subset of globals to be scanned: [%d] %s",
                         length(globals_t), hpaste(sQuote(names(globals_t))))
      names_t <- names(globals_t)

      ## Avoid recursive scanning of already scanned ("known") globals
      ## NOTE: 'globals_t' should be first in c() to make sure we dispatch
      ## to c() for Globals in all cases.
      skip_t <- c(globals_t, skip)
      
      for (gg in seq_along(globals_t)) {
        if (debug) mdebugf("+ scanning global #%d (%s) ...",
                           gg, sQuote(names_t[[gg]]))
        obj <- globals_t[[gg]]

        ## Is object 'obj' among the already identified globals?
        already_scanned <- any(vapply(skip, FUN = identical, obj, FUN.VALUE = NA, USE.NAMES = FALSE))
        if (already_scanned) next;

        env <- environment_of(obj) ## was 'env <- envir' in globals 0.8.0.

        is_formula_gg <- is_formula(obj)
        ## Formula terms often name columns in a data frame rather than
        ## objects in the formula's environment, so do not fail on missing
        ## symbols when recursively scanning formulas.
        mustExist_gg <- if (is_formula_gg) FALSE else mustExist

        globals_gg <- globalsOf(obj, envir = env, ..., method = method,
                                tweak = tweak,
                                locals = locals,
                                substitute = FALSE,
                                mustExist = mustExist_gg, unlist = unlist,
                                recursive = recursive,
                                skip = skip_t,
                                ignore = ignore)
        if (is_formula_gg && mustExist && length(globals_gg) > 0L) {
          globals_gg <- cleanup(globals_gg, drop = "missing")
        }
        if (length(globals_gg) > 0) {
          globals <- c(globals, globals_gg)

          skip_gg <- globals_gg[vapply(globals_gg, FUN = is_scannable, FUN.VALUE = NA, USE.NAMES = FALSE)]
          skip_t <- c(skip_t, skip_gg)
        }
      }
      globals <- unique(globals)
      if (debug) mdebugf("updated set of globals found: [%d] %s",
                         length(globals), hpaste(sQuote(names(globals))))
    } else {
      if (debug) mdebug("subset of globals to be scanned: [0]")
    }

    if (debug) mdebug_pop("recursive scan of preliminary globals ... done")
  }

  if (debug) mdebugf("globals found: [%d] %s",
                     length(globals), hpaste(sQuote(names(globals))))

  globals
} ## globalsOf()
