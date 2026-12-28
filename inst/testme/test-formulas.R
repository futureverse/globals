library(globals)

message("findGlobals() with formula ...")

g <- findGlobals(. ~ x + y : z, substitute = TRUE)
print(g)
assert_identical_sets(g, c("~", ".", "+", "x", ":", "y", "z"))

g <- findGlobals(map(1L, ~ typeof(.x)), substitute = TRUE)
print(g)
assert_identical_sets(g, c("map", "~", "typeof", ".x"))


message("- findGlobals() with NULL in the formula ...")
## BUG: https://github.com/HenrikBengtsson/globals/issues/59
for (substitute in c(TRUE, FALSE)) {
  message("- substitute = ", substitute)
  
  g <- findGlobals(. ~ NULL, substitute = substitute)
  print(g)
  assert_identical_sets(g, c(".", "~"))

  g <- findGlobals(NULL ~ NULL, substitute = substitute)
  print(g)
  assert_identical_sets(g, c("~"))

  g <- findGlobals(~ NULL, substitute = substitute)
  print(g)
  assert_identical_sets(g, c("~"))

  g <- findGlobals(NULL ~ ., substitute = substitute)
  print(g)
  assert_identical_sets(g, c("~", "."))
}

# ## substitute=FALSE
# Browse[2]> str(expr)
#  language ~NULL
# 
# ## substitute=TRUE
# Browse[2]> str(expr)
# Class 'formula'  language ~NULL
#   ..- attr(*, ".Environment")=<environment: R_GlobalEnv> 


message("- findGlobals() with ellipsis in formulas ...")
## BUG: https://github.com/HenrikBengtsson/globals/issues/62

g <- findGlobals(list(..., ..3) ~ list(., .x, ..., ..1, ..2))
print(g)
assert_identical_sets(g, c("~", "list", "...", "..3", ".", ".x", "..1", "..2"))

message("- findGlobals() with NULL in formulas ...")
## BUG: https://github.com/HenrikBengtsson/globals/issues/64

env <- new.env(parent = globalenv())
env$`~` <- function(...) "OVERRIDE!"

x <- ~ NULL
g <- eval(quote(findGlobals(x)), env)
assert_identical_sets(g, "~")

x <- list(~ NULL)
g <- eval(quote(findGlobals(x)), env)
assert_identical_sets(g, "~")

x <- list(NULL ~ NULL)
g <- eval(quote(findGlobals(x)), env)
assert_identical_sets(g, "~")

x <- list(NULL ~ b)
g <- eval(quote(findGlobals(x)), env)
assert_identical_sets(g, c("~", "b"))


message("findGlobals() with formula ... DONE")


message("globalsOf() with formula ...")

foo <- function(x) {
  map(1L, ~ typeof(x + .x))
}

g <- globalsOf(foo(1L), substitute = TRUE, mustExist = FALSE)
str(g)
assert_identical_sets(names(g), c("foo", "map", "{", "~", "typeof", "+", "x", ".x"))


message("- globalsOf() searches formula objects in their own environment ...")
## BUG: https://github.com/futureverse/globals/issues/87

df_f <- data.frame(
  y_col = 1:5,
  x_col = 6:10
)
const_f <- rep(0, nrow(df_f))
form_f <- y_col ~ x_col + const_f

for (method in c("ordered", "dfs")) {
  g <- globalsOf(quote({ model.matrix(form_f, data = df_f) }),
                 method = method, mustExist = TRUE)
  stopifnot(
    "const_f" %in% names(g),
    identical(g[["const_f"]], const_f),
    identical(attr(g, "where")[["const_f"]], globalenv()),
    !("y_col" %in% names(g)),
    !("x_col" %in% names(g))
  )

  g <- globalsOf(quote({ model.matrix(form_f, data = df_f) }),
                 method = method, mustExist = FALSE)
  stopifnot(
    "const_f" %in% names(g),
    identical(g[["const_f"]], const_f),
    identical(attr(g, "where")[["const_f"]], globalenv())
  )
  gc <- cleanup(g)
  stopifnot(
    "const_f" %in% names(gc),
    !("y_col" %in% names(gc)),
    !("x_col" %in% names(gc))
  )
}

## recursive = FALSE does not enter formula objects
g <- globalsOf(quote({ model.matrix(form_f, data = df_f) }), recursive = FALSE)
stopifnot(!("const_f" %in% names(g)))

## Look up globals in environment(formula), not caller's envir
caller <- function(form, data) {
  const_f <- 999
  globalsOf(quote(model.matrix(form, data = data)))
}
g <- caller(form_f, df_f)
stopifnot(
  "const_f" %in% names(g),
  identical(g[["const_f"]], const_f),
  identical(attr(g, "where")[["const_f"]], globalenv())
)

## locals = TRUE vs FALSE for a formula created in a local environment
form_local <- local({
  local_const_f <- 42
  y_col ~ x_col + local_const_f + const_f
})
g_lt <- globalsOf(quote(model.matrix(form_local, data = df_f)), locals = TRUE)
stopifnot(
  "local_const_f" %in% names(g_lt),
  identical(attr(g_lt, "where")[["local_const_f"]], environment(form_local)),
  "const_f" %in% names(g_lt)
)
g_lf <- globalsOf(quote(model.matrix(form_local, data = df_f)), locals = FALSE)
stopifnot(
  !("local_const_f" %in% names(g_lf)),
  "const_f" %in% names(g_lf)
)

## Formula with nested closure
offset_f <- 5
helper_f <- function(v) v + offset_f
form_helper <- y_col ~ helper_f(x_col)
g_h <- globalsOf(quote(model.matrix(form_helper, data = df_f)))
stopifnot(
  "helper_f" %in% names(g_h),
  "offset_f" %in% names(g_h)
)

## Formula with NULL environment, emptyenv() parent, and non-call object
form_null_env <- structure(y_col ~ x_col + const_f, .Environment = NULL)
g_ne <- globalsOf(quote(model.matrix(form_null_env, data = df_f)))
stopifnot(!("const_f" %in% names(g_ne)))

env_ep <- new.env(parent = emptyenv())
env_ep$k_ep <- 7
form_empty_parent <- structure(y_col ~ x_col + k_ep, .Environment = env_ep)
g_ep <- globalsOf(quote(model.matrix(form_empty_parent, data = df_f)))
stopifnot(
  "k_ep" %in% names(g_ep),
  identical(g_ep[["k_ep"]], 7),
  identical(attr(g_ep, "where")[["k_ep"]], env_ep)
)

form_noncall <- structure(1, class = "formula")
g_nc <- globalsOf(quote(identity(form_noncall)))
stopifnot("form_noncall" %in% names(g_nc))

## Self-referencing and mutually recursive formulas terminate
form_self <- ~ form_self
g_self <- globalsOf(quote(form_self))
stopifnot("form_self" %in% names(g_self))

fun_mut <- function() form_mut
form_mut <- ~ fun_mut()
g_mut <- globalsOf(quote(form_mut))
stopifnot(
  "form_mut" %in% names(g_mut),
  "fun_mut" %in% names(g_mut)
)

rm(list = c("df_f", "const_f", "form_f", "caller", "form_local",
            "offset_f", "helper_f", "form_helper", "form_null_env",
            "env_ep", "form_empty_parent", "form_noncall",
            "form_self", "fun_mut", "form_mut"))

message("globalsOf() with formula ... DONE")

