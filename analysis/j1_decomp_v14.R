# j1_decomp_v14.R (2026-12-01; paper v1.4) -- within/between-graph decomposition for the expanded candidate set W1-W8.
#
# Needs only the aggregated estimates results/j1_specs.csv (and results/j1_bootstrap.csv for the paired contrasts);
# no microdata. Writes results/j1_decomp_v14.txt and results/j1_decomp_v14_graphs.csv.
#
# Why: in the candidate set W1-W5 of paper v1.3 every identified graph licenses one or two specifications, so the
# between-graph share rho is 1 by construction (Okubo 2026a, p. 20: "a share built on worlds with one specification
# is a description, not a finding"). Paper v1.4 adds the graphs that the text already discussed:
#   W6/W7  no direct effect of grades on income (no G*->Y) and no report contamination by income or mediators
#          (grades optional; marriage = collider in W6, precision variable in W7). Same admissibility as the
#          diagnostic world "D2" of j1_jlps_application.R (results/j1_world_diagnostics.csv) for W7.
#   W8     grades confound (G*->Y) but the report R measures G* with error, no contamination: no admissible set
#          (the diagnostic world "D1").
# The admissible sets below were derived with the generalized adjustment criterion; analysis/j1_gac_check.py checks
# them independently with networkx d-separation (and reproduces the dagmv sets of W1-W5 in results/j1_validity.csv).
#
# Usage: Rscript j1_decomp_v14.R [results_dir]
args <- commandArgs(trailingOnly = TRUE)
resdir <- if (length(args) >= 1) args[1] else "../results"
specs <- read.csv(file.path(resdir, "j1_specs.csv"), stringsAsFactors = FALSE)
boot <- read.csv(file.path(resdir, "j1_bootstrap.csv"), stringsAsFactors = FALSE)

licensed <- list(
  W1 = "grades", W2 = c("grades", "married;grades"),
  W3 = "(none)", W4 = c("(none)", "married"),
  W6 = c("(none)", "grades"), W7 = c("(none)", "married", "grades", "married;grades"),
  W5 = character(0), W8 = character(0))
label <- c(W1 = "grades = confounder (R = G*), marriage = collider", W2 = "grades = confounder (R = G*), marriage = precision",
           W3 = "report = descendant of attainment, marriage = collider", W4 = "report = descendant of attainment, marriage = precision",
           W6 = "grades optional (no G*->Y, no contamination), marriage = collider", W7 = "grades optional, marriage = precision",
           W5 = "mixed (G*->Y and contamination): not identified", W8 = "confounder with error-laden report: not identified")
stopifnot(all(unlist(licensed) %in% specs$ctrl))

summ <- do.call(rbind, lapply(names(licensed), function(g) {
  s <- specs[specs$ctrl %in% licensed[[g]], ]
  n <- nrow(s)
  if (n == 0) return(data.frame(graph = g, n_specs = 0, mean = NA, sd_model = NA, mean_se = NA, sign_stab = NA, sig_rate = NA, robust_ratio = NA, var_n = NA))
  m <- mean(s$estimate); sdm <- if (n > 1) sd(s$estimate) else 0          # modeling SD as in dagmv (n - 1)
  data.frame(graph = g, n_specs = n, mean = m, sd_model = sdm, mean_se = mean(s$se),
             sign_stab = mean(sign(s$estimate) == sign(m)), sig_rate = mean(s$p < 0.05),
             robust_ratio = m / sqrt(mean(s$se^2) + sdm^2),
             var_n = mean((s$estimate - m)^2))                              # v_g of the paper (divided by n_g)
}))
summ$label <- label[summ$graph]
id <- summ[summ$n_specs > 0, ]

rho_of <- function(w) { w <- w / sum(w); mb <- sum(w * id$mean); b <- sum(w * (id$mean - mb)^2); wi <- sum(w * id$var_n); c(rho = b / (b + wi), within = wi, between = b) }
eq <- rho_of(rep(1, nrow(id)))
only14 <- rho_of(as.numeric(id$graph %in% c("W1", "W2", "W3", "W4")))

# bounds over the restricted simplex (every identified graph gets at least `floor`): optimise from many starts
bounds <- function(floor, starts = 300, seed = 20261201) {
  set.seed(seed); k <- nrow(id)
  to_w <- function(z) { e <- exp(z - max(z)); floor + (1 - k * floor) * e / sum(e) }
  best_min <- Inf; best_max <- -Inf
  for (i in seq_len(starts)) {
    z0 <- rnorm(k, sd = 3)
    o1 <- optim(z0, function(z) rho_of(to_w(z))[["rho"]], control = list(maxit = 4000, reltol = 1e-12))
    o2 <- optim(z0, function(z) -rho_of(to_w(z))[["rho"]], control = list(maxit = 4000, reltol = 1e-12))
    best_min <- min(best_min, rho_of(to_w(o1$par))[["rho"]]); best_max <- max(best_max, rho_of(to_w(o2$par))[["rho"]])
  }
  c(min = best_min, max = best_max)
}
b05 <- bounds(0.05); b10 <- bounds(0.10)
# Dirichlet(1) sweep over the identified graphs (stated: parameters 1, draws 50,000, seed 20261201)
set.seed(20261201); D <- 50000
g <- matrix(rgamma(D * nrow(id), shape = 1), ncol = nrow(id)); W <- g / rowSums(g)
dr <- apply(W, 1, function(w) rho_of(w)[["rho"]])
dq <- quantile(dr, c(0.05, 0.50, 0.95))

# implicit weights of the unique licensed specifications at equal graph weights
uniq <- unique(unlist(licensed[id$graph]))
imp <- sapply(uniq, function(cc) sum(sapply(id$graph, function(gg) if (cc %in% licensed[[gg]]) (1 / nrow(id)) / length(licensed[[gg]]) else 0)))

con <- boot[boot$sample == "pooled_25_45" & boot$quantity %in% c("delta_W34_minus_W12", "delta_none_minus_grades"), c("quantity", "point", "se", "q025", "q975")]

out <- c("== j1_decomp_v14: within/between-graph decomposition, candidate set W1-W8 (paper v1.4) ==", "",
         "Per candidate graph (licensed specifications only; sd_model with n - 1 as in dagmv; var_n = v_g divided by n_g):",
         capture.output(print(transform(summ[, c("graph", "n_specs", "mean", "sd_model", "mean_se", "sign_stab", "sig_rate", "robust_ratio", "var_n")],
                                        mean = round(mean, 4), sd_model = signif(sd_model, 3), mean_se = round(mean_se, 4), robust_ratio = round(robust_ratio, 2), var_n = signif(var_n, 4)), row.names = FALSE)),
         "", "Labels:", paste0("  ", summ$graph, ": ", summ$label),
         "", "Not identified by adjustment (excluded from rho, weights renormalised over the identified graphs): W5, W8", "",
         sprintf("rho at equal weights over W1-W4, W6, W7: %.4f   (within %.6g, between %.6g, total %.6g)", eq[["rho"]], eq[["within"]], eq[["between"]], eq[["within"]] + eq[["between"]]),
         sprintf("rho over W1-W4 only (paper v1.3): %.7f", only14[["rho"]]),
         sprintf("rho bounds, every identified graph weight >= 0.05: [%.4f, %.4f]", b05[["min"]], b05[["max"]]),
         sprintf("rho bounds, every identified graph weight >= 0.10: [%.4f, %.4f]", b10[["min"]], b10[["max"]]),
         sprintf("rho under Dirichlet(1) weights (50,000 draws, seed 20261201): 5th %.3f, 50th %.3f, 95th %.3f", dq[1], dq[2], dq[3]),
         "", "Implicit weights of the unique licensed specifications at equal graph weights:",
         paste0("  ", names(imp), " = ", sprintf("%.4f", imp)),
         "", "Paired-bootstrap contrasts (results/j1_bootstrap.csv; the within-W6/W7 disagreement is the grades-vs-none contrast):",
         capture.output(print(con, row.names = FALSE)))
writeLines(out, file.path(resdir, "j1_decomp_v14.txt"))
write.csv(summ, file.path(resdir, "j1_decomp_v14_graphs.csv"), row.names = FALSE)
cat(out, sep = "\n")
