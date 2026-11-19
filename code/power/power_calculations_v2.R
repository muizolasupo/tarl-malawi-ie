# ============================================================
# Malawi SCALE -- MDE Calculations
# Design: 3-level cluster RCT (zone → school → learner)
# Randomization: zones assigned to All-T / All-C / Mixed;
#                schools in Mixed zones individually assigned
# Date: 2026-06-17
# ============================================================

# ── Study parameters ─────────────────────────────────────────
n_schools   <- 380          # total schools (Karonga 182, Machinga 198)
n_zones     <- 31           # total zones (Karonga 13, Machinga 18)
m           <- 10           # learners assessed per school (primary case; see m_scenarios below for 12 vs 10 comparison)

# Zone type split from zone_group_sizes() in Randomization.Rmd:
#   Karonga (13): 5 Mixed, 4 All-T, 4 All-C
#   Machinga (18): 6 Mixed, 6 All-T, 6 All-C
n_mixed_zones <- 11         # 5 + 6
n_allT_zones  <- 10         # 4 + 6
n_allC_zones  <- 10         # 4 + 6
K_bar         <- n_schools / n_zones          # avg schools per zone ≈ 12.26

# ── ICC structure (3-level: zone → school → learner) ─────────
rho_zone    <- 0.065        # proportion of total variance at zone level
rho_school  <- 0.147        # proportion at school level (within zone)
rho_learner <- 1 - rho_zone - rho_school      # = 0.788 at learner level

# ── Baseline ANCOVA ──────────────────────────────────────────
R2 <- 0.45                  # baseline (EGRA/EGMA) explains 45% of total variance
# Residual factor applied uniformly across all three levels
resid <- 1 - R2             # = 0.55

# ── Statistical parameters ───────────────────────────────────
alpha  <- 0.05
power  <- 0.80
z_a    <- qnorm(1 - alpha / 2)    # 1.96
z_b    <- qnorm(power)             # 0.842
factor <- z_a + z_b                # 2.802

# ── Variance of school-level means (σ² = 1 in SD units) ──────
#
# Each school's mean learner score has three additive variance components:
#   zone level:    rho_zone  (shared by all schools in same zone)
#   school level:  rho_school (unique to each school, within zone)
#   sampling:      rho_learner / m  (from averaging m learners)
#
# After ANCOVA adjustment (× resid):

# (A) MARGINAL school-mean variance — uses ρ_zone + ρ_school
#     Conservative: appropriate when All-T / All-C zones mean schools in the
#     same zone share the same arm, so the zone effect does NOT cancel.
var_s_marginal <- (rho_zone + rho_school + rho_learner / m) * resid

# (B) CONDITIONAL school-mean variance — uses ρ_school only
#     Optimistic: appropriate for Mixed zones where T and C schools share a
#     zone, so the zone random effect cancels in the within-zone comparison.
var_s_conditional <- (rho_school + rho_learner / m) * resid

# ── Design effects (for reference) ───────────────────────────
DEFF_marginal    <- 1 + (m - 1) * (rho_zone + rho_school)   # design effect, marginal ICC
DEFF_conditional <- 1 + (m - 1) * rho_school                 # design effect, conditional ICC
# Upper bound (if zones were sole randomization unit):
DEFF_zone_only   <- 1 + (m - 1) * rho_school + m * (K_bar - 1) * rho_zone  # upper bound

# ── MDE and power functions ───────────────────────────────────
mde <- function(J_T, J_C, var_sm) {
  factor * sqrt(var_sm * (1/J_T + 1/J_C))
}

power_at <- function(delta, J_T, J_C, var_sm) {
  SE    <- sqrt(var_sm * (1/J_T + 1/J_C))
  z_eff <- abs(delta) / SE - z_a
  pnorm(z_eff)
}

# ── Scenario ─────────────────────────────────────────────────
scenarios <- list(
  S1 = list(label = "220 T / 160 C (implemented)", J_T = 220, J_C = 160)
)

# ── Summary table ────────────────────────────────────────────
cat("\n========================================================\n")
cat("  Malawi SCALE -- MDE Summary\n")
cat("  3-level design: zone → school (cluster) → learner\n")
cat("  ρ_zone = 0.065  |  ρ_school = 0.147  |  m = 10\n")
cat("  ANCOVA R² = 0.45  |  α = 0.05 two-sided  |  power = 80%\n")
cat("========================================================\n\n")

cat(sprintf("  Design effects (reference):\n"))
cat(sprintf("    DEFF marginal (ρ_zone+ρ_school, m=10) : %.2f\n", DEFF_marginal))
cat(sprintf("    DEFF conditional (ρ_school only, m=10): %.2f\n", DEFF_conditional))
cat(sprintf("    DEFF upper bound (zone-level RCT)     : %.2f\n\n", DEFF_zone_only))

for (s in scenarios) {
  mde_m <- mde(s$J_T, s$J_C, var_s_marginal)
  mde_c <- mde(s$J_T, s$J_C, var_s_conditional)
  cat(sprintf("  %s\n", s$label))
  cat(sprintf("    Total schools    : %d T  +  %d C  = %d schools\n", s$J_T, s$J_C, s$J_T + s$J_C))
  cat(sprintf("    Total learners   : %d T  + %d C  = %d learners\n",
              s$J_T * m, s$J_C * m, (s$J_T + s$J_C) * m))
  cat(sprintf("    MDE (marginal ICC)    : %.3f SD\n", mde_m))
  cat(sprintf("    MDE (conditional ICC) : %.3f SD\n", mde_c))
  cat("\n")
}

# ── Multiple-testing correction (2 outcomes: literacy + numeracy) ────────────
# McConnell-Vera-Hernandez: alpha_adj = 1 - (1 - alpha)^(1/sqrt(k))
# More powerful than Bonferroni while controlling family-wise error rate.
k_outcomes    <- 2                                         # literacy + numeracy
alpha_adj     <- 1 - (1 - alpha)^(1 / sqrt(k_outcomes))  # ≈ 0.0356
z_a_adj       <- qnorm(1 - alpha_adj / 2)                 # ≈ 2.10
factor_adj    <- z_a_adj + z_b                             # replaces factor for 2-outcome case

mde_adj <- function(J_T, J_C, var_sm) {
  factor_adj * sqrt(var_sm * (1/J_T + 1/J_C))
}

power_at_adj <- function(delta, J_T, J_C, var_sm) {
  SE    <- sqrt(var_sm * (1/J_T + 1/J_C))
  z_eff <- abs(delta) / SE - z_a_adj
  pnorm(z_eff)
}

# ── Attrition sensitivity ─────────────────────────────────────
# School-level attrition: entire schools become unavailable at endline.
# Attrition applied proportionally to both arms.
attrition_rates <- c(0.00, 0.05, 0.10, 0.15, 0.20)

# ── Power table at key effect sizes ──────────────────────────
key_deltas <- c(0.10, 0.12, 0.15, 0.18, 0.20, 0.25, 0.30)

cat("--------------------------------------------------------\n")
cat("  Power by effect size (marginal ICC, conservative)\n")
cat("  No attrition | Single outcome (alpha = 0.05)\n")
cat("--------------------------------------------------------\n")
cat(sprintf("  %-12s  %-20s\n", "Effect (SD)", "220T/160C"))
cat(sprintf("  %-12s  %-20s\n", "----------", "---------------------"))
for (d in key_deltas) {
  p1 <- power_at(d, 220, 160, var_s_marginal)
  cat(sprintf("  %-12s  %-20s\n",
              sprintf("%.2f SD", d),
              sprintf("%.1f%%", p1 * 100)))
}

cat("\n")
cat("  Power by effect size (marginal ICC, conservative)\n")
cat("  No attrition | Two outcomes: literacy + numeracy\n")
cat(sprintf("  McConnell-Vera-Hernandez alpha_adj = %.4f  (z = %.3f)\n",
            alpha_adj, z_a_adj))
cat("--------------------------------------------------------\n")
cat(sprintf("  %-12s  %-20s\n", "Effect (SD)", "220T/160C"))
cat(sprintf("  %-12s  %-20s\n", "----------", "---------------------"))
for (d in key_deltas) {
  p1 <- power_at_adj(d, 220, 160, var_s_marginal)
  cat(sprintf("  %-12s  %-20s\n",
              sprintf("%.2f SD", d),
              sprintf("%.1f%%", p1 * 100)))
}

# ── Attrition sensitivity tables ─────────────────────────────
cat("\n========================================================\n")
cat("  ATTRITION SENSITIVITY: MDE by attrition rate\n")
cat("  School-level attrition, applied proportionally to both arms\n")
cat("  Marginal ICC (conservative) | alpha = 0.05 two-sided\n")
cat("========================================================\n\n")

cat("  Single outcome (literacy OR numeracy)\n")
cat("--------------------------------------------------------\n")
cat(sprintf("  %-12s  %-12s  %-14s\n",
            "Attrition", "Schools left", "MDE (SD)"))
cat(sprintf("  %-12s  %-12s  %-14s\n",
            "---------", "------------", "-------------"))
for (a in attrition_rates) {
  J_T1 <- floor(220 * (1 - a));  J_C1 <- floor(160 * (1 - a))
  m1 <- mde(J_T1, J_C1, var_s_marginal)
  cat(sprintf("  %-12s  %-12s  %-14s\n",
              sprintf("%.0f%%", a * 100),
              sprintf("%d + %d = %d", J_T1, J_C1, J_T1 + J_C1),
              sprintf("%.3f", m1)))
}

# Cleaner version:
cat("\n  Reformatted:\n")
cat(sprintf("  %-12s  %-8s  %-8s\n", "Attrition", "Rem.", "MDE"))
cat(sprintf("  %-12s  %-8s  %-8s\n", "---------", "-------", "------"))
for (a in attrition_rates) {
  J_T1 <- floor(220 * (1 - a));  J_C1 <- floor(160 * (1 - a))
  m1 <- mde(J_T1, J_C1, var_s_marginal)
  cat(sprintf("  %-12s  %-8s  %-8s\n",
              sprintf("%.0f%%", a * 100),
              sprintf("%dT/%dC", J_T1, J_C1),
              sprintf("%.3f SD", m1)))
}

cat("\n  Two outcomes: literacy + numeracy (McConnell-Vera-Hernandez)\n")
cat(sprintf("  alpha_adj = %.4f\n", alpha_adj))
cat(sprintf("  %-12s  %-8s  %-8s\n", "Attrition", "Rem.", "MDE"))
cat(sprintf("  %-12s  %-8s  %-8s\n", "---------", "-------", "------"))
for (a in attrition_rates) {
  J_T1 <- floor(220 * (1 - a));  J_C1 <- floor(160 * (1 - a))
  m1 <- mde_adj(J_T1, J_C1, var_s_marginal)
  cat(sprintf("  %-12s  %-8s  %-8s\n",
              sprintf("%.0f%%", a * 100),
              sprintf("%dT/%dC", J_T1, J_C1),
              sprintf("%.3f SD", m1)))
}

# ── Power at 0.15 SD across attrition (quick reference) ──────
cat("\n--------------------------------------------------------\n")
cat("  Power at delta = 0.15 SD across attrition scenarios\n")
cat("  (marginal ICC; left = single outcome, right = 2 outcomes)\n")
cat("--------------------------------------------------------\n")
cat(sprintf("  %-12s  %-22s\n", "Attrition", "220T/160C"))
cat(sprintf("  %-12s  %-10s  %-10s\n",
            "---------", "1 outcome", "2 outcomes"))
for (a in attrition_rates) {
  J_T1 <- floor(220 * (1 - a));  J_C1 <- floor(160 * (1 - a))
  cat(sprintf("  %-12s  %-10s  %-10s\n",
              sprintf("%.0f%%", a * 100),
              sprintf("%.1f%%", power_at(0.15,     J_T1, J_C1, var_s_marginal) * 100),
              sprintf("%.1f%%", power_at_adj(0.15, J_T1, J_C1, var_s_marginal) * 100)))
}

# ── Allocation efficiency note ────────────────────────────────
cat("\n--------------------------------------------------------\n")
cat("  Allocation efficiency (no attrition)\n")
cat("--------------------------------------------------------\n")
eff_s1 <- 4 * 220 * 160 / (220 + 160)^2
cat(sprintf("  Allocation efficiency vs equal split : %.4f (%.1f%% loss)\n",
            eff_s1, (1 - eff_s1) * 100))
cat(sprintf("  Equivalent school reduction          : %.1f schools\n",
            n_schools - n_schools * eff_s1))

# ── Zone-level precision check ────────────────────────────────
cat("\n--------------------------------------------------------\n")
cat("  Zone-level comparison (All-T vs All-C zones only)\n")
cat("--------------------------------------------------------\n")
var_zone_mean <- (rho_zone + rho_school / K_bar + rho_learner / (K_bar * m)) * resid
mde_zone      <- mde(n_allT_zones, n_allC_zones, var_zone_mean)
mde_zone_adj  <- mde_adj(n_allT_zones, n_allC_zones, var_zone_mean)
mde_mixed     <- mde(round(n_mixed_zones * K_bar / 2),
                     round(n_mixed_zones * K_bar / 2), var_s_conditional)

cat(sprintf("  All-T zones: %d  |  All-C zones: %d\n", n_allT_zones, n_allC_zones))
cat(sprintf("  MDE between-zone only (1 outcome) : %.3f SD\n", mde_zone))
cat(sprintf("  MDE between-zone only (2 outcomes): %.3f SD\n", mde_zone_adj))
cat(sprintf("  MDE within-zone (Mixed) only      : %.3f SD\n", mde_mixed))

cat("\n========================================================\n")
cat("  SUMMARY\n")
cat("  Adding a 2nd outcome (McConnell-Vera-Hernandez) raises\n")
cat("  the MDE relative to a single outcome.\n")
cat("  At 20%% attrition, MDE rises vs no attrition.\n")
cat("========================================================\n")

# ============================================================
# SAMPLE-PER-SCHOOL SENSITIVITY: 12 vs 10 children per school
# Fixed allocation: 220 T / 160 C (380 schools total)
# ============================================================

m_scenarios <- list(
  m12 = list(label = "12 children per school", m = 12),
  m10 = list(label = "10 children per school", m = 10)
)

var_s_marginal_m    <- function(mm) (rho_zone + rho_school + rho_learner / mm) * resid
var_s_conditional_m <- function(mm) (rho_school + rho_learner / mm) * resid
DEFF_marginal_m     <- function(mm) 1 + (mm - 1) * (rho_zone + rho_school)
DEFF_conditional_m  <- function(mm) 1 + (mm - 1) * rho_school

J_T_fixed <- 220
J_C_fixed <- 160

cat("\n\n========================================================\n")
cat("  SAMPLE-PER-SCHOOL SENSITIVITY: 12 vs 10 children/school\n")
cat("  Fixed allocation: 220 T / 160 C (380 schools)\n")
cat("========================================================\n\n")

cat("  Design effects\n")
cat("--------------------------------------------------------\n")
cat(sprintf("  %-30s  %-10s  %-10s\n", "", "m = 12", "m = 10"))
cat(sprintf("  %-30s  %-10s  %-10s\n", "", "------", "------"))
cat(sprintf("  %-30s  %-10.2f  %-10.2f\n", "DEFF marginal (zone+school)",
            DEFF_marginal_m(12), DEFF_marginal_m(10)))
cat(sprintf("  %-30s  %-10.2f  %-10.2f\n", "DEFF conditional (school only)",
            DEFF_conditional_m(12), DEFF_conditional_m(10)))

cat("\n  MDE results (220 T / 160 C)\n")
cat("--------------------------------------------------------\n")
cat(sprintf("  %-30s  %-10s  %-10s\n", "", "m = 12", "m = 10"))
cat(sprintf("  %-30s  %-10s  %-10s\n", "", "------", "------"))
cat(sprintf("  %-30s  %-10s  %-10s\n", "Total learners",
            format(380 * 12, big.mark = ","), format(380 * 10, big.mark = ",")))
cat(sprintf("  %-30s  %-10.3f  %-10.3f\n", "MDE, marginal ICC (SD)",
            mde(J_T_fixed, J_C_fixed, var_s_marginal_m(12)),
            mde(J_T_fixed, J_C_fixed, var_s_marginal_m(10))))
cat(sprintf("  %-30s  %-10.3f  %-10.3f\n", "MDE, conditional ICC (SD)",
            mde(J_T_fixed, J_C_fixed, var_s_conditional_m(12)),
            mde(J_T_fixed, J_C_fixed, var_s_conditional_m(10))))
cat(sprintf("  %-30s  %-10.3f  %-10.3f\n", "MDE, 2 outcomes, marginal (SD)",
            mde_adj(J_T_fixed, J_C_fixed, var_s_marginal_m(12)),
            mde_adj(J_T_fixed, J_C_fixed, var_s_marginal_m(10))))

cat("\n  Power at key effect sizes (marginal ICC, single outcome)\n")
cat("--------------------------------------------------------\n")
cat(sprintf("  %-12s  %-10s  %-10s\n", "Effect (SD)", "m = 12", "m = 10"))
cat(sprintf("  %-12s  %-10s  %-10s\n", "----------", "------", "------"))
for (d in key_deltas) {
  cat(sprintf("  %-12s  %-10s  %-10s\n",
              sprintf("%.2f SD", d),
              sprintf("%.1f%%", power_at(d, J_T_fixed, J_C_fixed, var_s_marginal_m(12)) * 100),
              sprintf("%.1f%%", power_at(d, J_T_fixed, J_C_fixed, var_s_marginal_m(10)) * 100)))
}

cat("\n  MDE by attrition rate (marginal ICC, single outcome)\n")
cat("--------------------------------------------------------\n")
cat(sprintf("  %-12s  %-14s  %-10s  %-10s\n", "Attrition", "Rem. (T/C)", "m=12 MDE", "m=10 MDE"))
cat(sprintf("  %-12s  %-14s  %-10s  %-10s\n", "---------", "-----------", "--------", "--------"))
for (a in attrition_rates) {
  J_T_a <- floor(J_T_fixed * (1 - a));  J_C_a <- floor(J_C_fixed * (1 - a))
  cat(sprintf("  %-12s  %-14s  %-10s  %-10s\n",
              sprintf("%.0f%%", a * 100),
              sprintf("%dT/%dC", J_T_a, J_C_a),
              sprintf("%.3f SD", mde(J_T_a, J_C_a, var_s_marginal_m(12))),
              sprintf("%.3f SD", mde(J_T_a, J_C_a, var_s_marginal_m(10)))))
}

cat(sprintf("\n  MDE ratio (m=10 / m=12), single outcome : %.4f\n",
            mde(J_T_fixed, J_C_fixed, var_s_marginal_m(10)) /
            mde(J_T_fixed, J_C_fixed, var_s_marginal_m(12))))
cat(sprintf("  MDE ratio (m=10 / m=12), 2 outcomes     : %.4f\n",
            mde_adj(J_T_fixed, J_C_fixed, var_s_marginal_m(10)) /
            mde_adj(J_T_fixed, J_C_fixed, var_s_marginal_m(12))))
