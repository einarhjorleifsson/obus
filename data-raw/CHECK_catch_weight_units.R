# Check: how far do DATRAS catch weights disagree with their lengths, and why?
#
# Run by hand. Nothing here is package code and nothing is published. It is
# the reproducible form of an analysis first run on 2026-12-17 against
# tables-v2026.12; it prints every number and hard-codes none.
#
# THE QUESTION. Reported catch weights are widely said to be suspect: category
# weights that do not add up, and weights that disagree with what the lengths
# predict through a length-weight relation. How large is the disagreement, and
# how much of it has a cause -- wrong units for weight or length, or anything
# else -- with an exact factor that could justify reporting a correction?
#
# THE COMPARISON. Per haul and species, obus:::.dr_lw_compare() (the engine of
# dr_check_weights()), keeping groups with one HL_summary row (n_rows == 1, no
# SpeciesValidity split): lr = log10(predicted / reported). A misfit is more
# than twofold off. It judges the weight only where the relation is fitted
# from CA (lw_source "ca_fit"); a borrowed relation is a weaker judge.
#
# THE WITNESSES, each independent of the catch weight:
#   CA in the same haul    the relation checked on that haul's own fish
#                          (ca_lr), and their mean log length (ca_L)
#   the length test        the haul's mean log length against the species'
#                          median in good hauls from 2004 on, or against CA's
#   the submission         survey x country x year x quarter x species: a unit
#                          is a convention, so it is shared by the submission
#   expected scatter       from the width of each length class, how much fish
#                          of one length vary in weight (CA, per species), and
#                          the reported weight's scale division
# References come from 2004 on, so old unit errors cannot bias the yardstick.
#
# CHANCE. Every cause that predicts an exact factor is placebo-tested: the
# same rule with the target moved half a power of ten, or the background in
# the bins beside the target. A signature counts only beyond its chance rate.
# Beware the twofold line: a target near log10(2) (a 30-minute haul's per-hour
# factor, pounds against kilograms) shows a false excess because the misfits
# are selected on that line. Section 5 shows the step.
#
# SECTIONS
#   1  category weights against their own totals, and the sub-sample identity
#   2  the comparison, with its features
#   3  the classification, by era, with chance rates
#   4  the expected-scatter model's calibration
#   5  causes tested and rejected, or tiny
#   6  DateofCalculation against the hundredfold error
#   7  before 2004: the factor per submission
#   8  the figure, by year and cause
#
# Needs network access (dr_con()) and a few GB of memory; about a quarter of
# an hour. No DATRAS or DATRASextra.

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(ggplot2)
  library(obus)
})
tol <- log10(2)
period <- function(y) case_when(y < 1990 ~ "before 1990", y < 2000 ~ "1990s", y < 2010 ~ "2000s",
                                y < 2020 ~ "2010s", .default = "2020s")
show <- function(x, ...) print(as.data.frame(x), row.names = FALSE, ...)

# ---- 1. Category weights ---------------------------------------------------
# A1: the sum the field description allows (one weight per haul, species,
# category, sex and development stage) against obus's w_haul rule, which takes
# a weight repeated across sexes once, and under DataType P across
# pseudo-categories. A2: SubsampleWeight x SubsamplingFactor against
# SpeciesCategoryWeight on the same category row (PLAN-qc-checks.md H-W0).
cat("\n== 1. Category weights\n")
hh_dt <- dr_con("HH") |> select(.id, DataType)
cats <- dr_con("HL") |>
  filter(!is.na(SpeciesCategoryWeight), SpeciesCategoryWeight > 0) |>
  inner_join(hh_dt, by = ".id")
spec <- cats |>
  distinct(.id, Survey, Year, Country, DataType, Valid_Aphia, SpeciesValidity, SpeciesCategory,
           SpeciesSex, DevelopmentStage, SpeciesCategoryWeight) |>
  group_by(.id, Survey, Year, Country, DataType, Valid_Aphia, SpeciesValidity) |>
  summarise(w_spec = sum(SpeciesCategoryWeight), .groups = "drop")
ob <- cats |>
  mutate(.wgt_cat = if_else(DataType == "P", substr(as.character(SpeciesCategory), 1L, 1L),
                            as.character(SpeciesCategory))) |>
  distinct(.id, Valid_Aphia, SpeciesValidity, .wgt_cat, SpeciesCategoryWeight) |>
  group_by(.id, Valid_Aphia, SpeciesValidity) |>
  summarise(w_obus = sum(SpeciesCategoryWeight), .groups = "drop")
a1 <- inner_join(spec, ob, by = c(".id", "Valid_Aphia", "SpeciesValidity")) |>
  mutate(infl = w_spec / w_obus) |> collect() |> mutate(period = period(Year))
cat("haul x species x validity groups:", nrow(a1),
    "; share where summing exceeds w_haul's rule:", round(100 * mean(a1$infl > 1.001), 1), "%",
    "; weight added:", round(100 * (sum(a1$w_spec) / sum(a1$w_obus) - 1), 1), "%\n")
a1 |> group_by(period) |>
  summarise(groups = n(), pct_inflated = round(100 * mean(infl > 1.001), 1),
            pct_weight_added = round(100 * (sum(w_spec) / sum(w_obus) - 1), 1)) |> show()
a1 |> filter(infl > 1.001) |> count(factor = round(infl)) |> mutate(pct = round(100 * n / sum(n), 1)) |> show()
a1 |> group_by(Survey) |>
  summarise(groups = n(), pct_inflated = round(100 * mean(infl > 1.001), 1),
            pct_weight_added = round(100 * (sum(w_spec) / sum(w_obus) - 1), 1)) |>
  arrange(desc(pct_weight_added)) |> head(10) |> show()

a2 <- cats |>
  filter(!is.na(SubsampleWeight), SubsampleWeight > 0) |>
  distinct(.id, Year, DataType, Valid_Aphia, SpeciesCategory, SpeciesSex, DevelopmentStage,
           SpeciesCategoryWeight, SubsampleWeight, SubsamplingFactor) |>
  collect() |>
  mutate(ok = abs(log10(SubsampleWeight * SubsamplingFactor / SpeciesCategoryWeight)) < log10(1.25))
cat("\nsub-sample identity (raised sub-sample weight within 25% of the category weight):\n")
a2 |> group_by(DataType_C = DataType == "C", before_1990 = Year < 1990) |>
  summarise(rows = n(), pass_pct = round(100 * mean(ok, na.rm = TRUE), 1), .groups = "drop") |> show()
rm(cats, spec, ob, a1, a2); invisible(gc())

# ---- 2. The comparison and its features ------------------------------------
cat("\n== 2. The comparison\n")
len <- dr_con("HL_length"); smry <- dr_con("HL_summary"); lwl <- dr_con("length_weight")
F <- obus:::.dr_lw_compare(len, smry, lwl) |>
  filter(n_rows == 1L) |>
  inner_join(dr_con("HH") |> select(.id, Survey, Year, Quarter, Country, Platform, Gear,
                                    DataType, HaulDuration, DateofCalculation), by = ".id") |>
  collect()
fishn <- len |> group_by(.id, Valid_Aphia) |> summarise(measured = sum(n_measured), .groups = "drop") |> collect()
flags <- dr_con("hl_flag") |>
  filter(code %in% c("CNT_SF_RESET", "CNT_RAISE_LOST", "CNT_LEN_DUP", "CNT_LEN_HIGH", "CNT_SF_UNRECONCILED",
                     "CNT_DIRECTIONAL", "CNT_OTHER", "CNT_C_SUBSAMPLE_HIDDEN", "WGT_CAT_REPEAT_R")) |>
  group_by(.id, Valid_Aphia) |> summarise(cnt_flag = min(code), .groups = "drop") |> collect()
lw <- collect(lwl) |> select(Valid_Aphia, a, b, lw_source)
sp <- dr_con("species") |> select(Valid_Aphia, latin, class, genus, family) |> collect()
catk <- dr_con("HL") |>
  distinct(.id, Valid_Aphia, SpeciesValidity, SpeciesCategory, SpeciesSex, DevelopmentStage,
           SpeciesCategoryWeight, SubsampleWeight, SubsamplingFactor) |>
  group_by(.id, Valid_Aphia) |>
  summarise(n_sex = n_distinct(SpeciesSex),
            sf_max = max(SubsamplingFactor, na.rm = TRUE),
            sf_impl_max = max(SpeciesCategoryWeight / SubsampleWeight, na.rm = TRUE), .groups = "drop") |> collect()
sm <- smry |> group_by(.id, Valid_Aphia) |>
  summarise(n_totalnumber = sum(n_totalnumber, na.rm = TRUE), n_haul_s = sum(n_haul, na.rm = TRUE), .groups = "drop") |> collect()
ln <- len |> mutate(lm = log10(length_cm + accuracy / 2)) |>
  group_by(.id, Valid_Aphia) |>
  summarise(L = sum(n_haul * lm, na.rm = TRUE) / sum(n_haul, na.rm = TRUE), .groups = "drop") |> collect()

# CA: the relation on each haul's own fish, and per species how much fish of
# one length vary in weight
ca <- dr_con("CA") |> filter(IndividualWeight > 0, LengthClass > 0) |>
  select(.id, Valid_Aphia, LengthCode, LengthClass, IndividualWeight) |> collect() |>
  mutate(acc = case_when(LengthCode == "." ~ 0.1, LengthCode == "0" ~ 0.5, LengthCode == "1" ~ 1,
                         LengthCode == "5" ~ 5, .default = NA),
         Lmid = ifelse(LengthCode %in% c(".", "0"), LengthClass / 10, LengthClass) + acc / 2) |>
  filter(!is.na(Lmid)) |> inner_join(lw |> select(Valid_Aphia, a, b), by = "Valid_Aphia") |>
  mutate(r = log10(a * Lmid^b / IndividualWeight)) |> filter(is.finite(r))
C <- ca |> group_by(.id, Valid_Aphia) |> summarise(ca_n = n(), ca_lr = median(r), ca_L = mean(log10(Lmid)), .groups = "drop")
sig <- ca |> group_by(Valid_Aphia) |> summarise(sig_ind = 1.4826 * mad(r), .groups = "drop")
rm(ca); invisible(gc())

# the expected-scatter terms per haul and species
con <- dbplyr::remote_con(len)
duckdb::duckdb_register(con, "cwu_sig", sig, overwrite = TRUE)
duckdb::duckdb_register(con, "cwu_lw", lw |> select(Valid_Aphia, a, b), overwrite = TRUE)
V <- len |>
  inner_join(tbl(con, "cwu_lw"), by = "Valid_Aphia") |> inner_join(tbl(con, "cwu_sig"), by = "Valid_Aphia") |>
  mutate(Lm = length_cm + accuracy / 2, n = coalesce(n_measured, n_haul), w = a * Lm^b,
         v = n * w * w * ((b * accuracy / (sqrt(12) * Lm))^2 + (log(10) * sig_ind)^2)) |>
  group_by(.id, Valid_Aphia) |> summarise(V = sum(v, na.rm = TRUE), W = sum(n * w, na.rm = TRUE), .groups = "drop") |> collect()

F <- F |>
  left_join(fishn, by = c(".id", "Valid_Aphia")) |> left_join(flags, by = c(".id", "Valid_Aphia")) |>
  left_join(lw |> select(Valid_Aphia, b, lw_source), by = "Valid_Aphia") |> left_join(sp, by = "Valid_Aphia") |>
  left_join(catk, by = c(".id", "Valid_Aphia")) |> left_join(sm, by = c(".id", "Valid_Aphia")) |>
  left_join(ln, by = c(".id", "Valid_Aphia")) |> left_join(C, by = c(".id", "Valid_Aphia")) |>
  left_join(V, by = c(".id", "Valid_Aphia")) |>
  mutate(lr = log10(w_modelled / w_measured), ca_fit = lw_source == "ca_fit")
rm(fishn, flags, catk, sm, ln, C, V); invisible(gc())
cat("haul x species compared:", nrow(F), "; with a relation fitted from CA:", round(100 * mean(F$ca_fit), 1), "%\n")
F |> group_by(period = period(Year)) |>
  summarise(n = n(), within_25pct = round(100 * mean(abs(lr) < log10(1.25)), 1),
            beyond_2x = round(100 * mean(abs(lr) > tol), 1), beyond_5x = round(100 * mean(abs(lr) > log10(5)), 1)) |> show()
cat("\nbeyond twofold, by the source of the relation:\n")
F |> group_by(lw_source) |> summarise(n = n(), median_ratio = round(10^median(lr), 2),
                                      beyond_2x = round(100 * mean(abs(lr) > tol), 1)) |> arrange(desc(n)) |> show()

# ---- 3. Classification ------------------------------------------------------
cat("\n== 3. Classification\n")
post <- F$Year >= 2004
good <- abs(F$lr) < log10(1.25)
Lref <- bind_rows(F[good & post, ] |> mutate(src = 1), F[good & !post, ] |> mutate(src = 2)) |>
  group_by(Valid_Aphia) |> summarise(Lref = median(L[src == min(src)], na.rm = TRUE), .groups = "drop")
sub <- F |> group_by(Survey, Country, Year, Quarter, Valid_Aphia) |> summarise(sub_med = median(lr), sub_n = n(), .groups = "drop")
beta <- sub |> filter(sub_n >= 3) |> mutate(post = Year >= 2004) |> group_by(Valid_Aphia) |>
  summarise(beta = if (any(post)) median(sub_med[post]) else median(sub_med), .groups = "drop")
F <- F |> left_join(Lref, by = "Valid_Aphia") |> left_join(beta, by = "Valid_Aphia") |>
  left_join(sub, by = c("Survey", "Country", "Year", "Quarter", "Valid_Aphia")) |>
  mutate(beta = coalesce(beta, 0),
         has_ca = !is.na(ca_n) & ca_n >= 3,
         dLs = L - Lref, dLca = ifelse(has_ca, L - ca_L, NA),
         n_len = case_when(has_ca & abs(dLca) > 0.6 ~ pmax(-2, pmin(2, round(dLca))),
                           !is.na(dLs) & abs(dLs) > 0.6 ~ pmax(-2, pmin(2, round(dLs))), .default = 0),
         base_off = ifelse(has_ca & abs(ca_lr) <= 0.5, ca_lr, beta),
         r2 = lr - base_off - b * n_len,
         sub_r = ifelse(sub_n >= 3, sub_med - beta - b * n_len, NA),
         sub_unit = !is.na(sub_r) & round(sub_r) != 0 & abs(sub_r - round(sub_r)) < 0.15,
         D = case_when(w_measured %% 10 == 0 ~ 10, w_measured %% 5 == 0 ~ 5, w_measured %% 1 == 0 ~ 1, .default = 0.1),
         t_tn = ifelse(n_totalnumber > 0 & n_haul_s > 0, log10(n_haul_s / n_totalnumber), NA),
         t_tn = ifelse(abs(t_tn) > 0.15, t_tn, NA),
         t_sfi = ifelse(is.finite(sf_impl_max) & sf_impl_max > 0 & is.finite(sf_max), log10(sf_max / sf_impl_max), NA),
         t_sfi = ifelse(abs(t_sfi) > 0.15, t_sfi, NA),
         sd_fish = sqrt(V) / W / log(10), sd_round = (D / sqrt(12)) / w_measured / log(10),
         z = lr / sqrt(coalesce(sd_fish, 0)^2 + sd_round^2 + (1.4826 * 0.047)^2))
# weights swapped between two misfitting species of one haul
mis <- F |> filter(abs(lr) > tol) |> select(.id, Valid_Aphia, w_measured, w_modelled)
sw <- mis |> inner_join(mis, by = ".id", suffix = c("", ".o"), relationship = "many-to-many") |>
  filter(Valid_Aphia != Valid_Aphia.o, abs(log10(w_modelled.o / w_measured)) < log10(1.5),
         abs(log10(w_modelled / w_measured.o)) < log10(1.5)) |>
  distinct(.id, Valid_Aphia) |> mutate(swap = TRUE)
F <- F |> left_join(sw, by = c(".id", "Valid_Aphia")) |> mutate(swap = coalesce(swap, FALSE))
# each misfit gets the first cause whose exact prediction it meets; shift = 0.5
# moves every unit target half a power of ten, which gives the chance rate
classify <- function(F, shift = 0) {
  F |> mutate(r = r2 - shift, m = round(r),
              hit_l = n_len != 0 & abs(r - m) < 0.2,
              hit_ws = n_len == 0 & m != 0 & abs(r - m) < 0.15 & sub_unit,
              hit_wi = n_len == 0 & m != 0 & abs(r - m) < 0.05 & !sub_unit,
              cause = case_when(
                abs(lr) <= tol ~ "fits",
                hit_l & m != 0 ~ "A. length and weight unit",
                hit_l ~ "A. length unit",
                hit_ws ~ "A. weight unit, shared by the submission",
                hit_wi ~ "A. power-of-ten slip in this haul alone",
                swap ~ "B. weights swapped between two species",
                !is.na(t_tn) & abs(lr - t_tn) < 0.1 ~ "B. lengths mis-raised (TotalNumber agrees)",
                !is.na(t_sfi) & abs(lr - t_sfi) < 0.1 ~ "B. SF disagrees with CatWgt/SubWgt",
                !is.na(cnt_flag) ~ "B. count problem flagged by obus",
                abs(w_measured - w_modelled) <= D ~ "C. within one scale division",
                !is.na(z) & abs(z) <= 3 ~ "C. within the data's own precision",
                has_ca & abs(lr - ca_lr) <= tol ~ "D. relation off for these fish (CA, same haul)",
                !ca_fit & abs(lr - beta) <= tol ~ "D. borrowed relation off for the species",
                sub_n >= 5 & abs(lr - sub_med) <= tol ~ "E. offset shared by the submission",
                has_ca & abs(ca_lr) <= 0.15 ~ "G. catch weight wrong (CA fits), cause unknown",
                .default = "H. unexplained")) |> pull(cause)
}
F$cause <- classify(F); F$placebo <- classify(F, 0.5)
tab <- function(d, lab) {
  M <- d |> filter(cause != "fits")
  a <- count(M, cause); p <- d |> filter(placebo != "fits") |> count(placebo, name = "chance") |> rename(cause = placebo)
  cat("\n--", lab, ": compared", nrow(d), "; misfits", nrow(M), sprintf("(%.2f%%)", 100 * nrow(M) / nrow(d)),
      "\n   ('chance' is a test only for the A classes; below them it shows where rows flow)\n")
  full_join(a, p, by = "cause") |> mutate(across(c(n, chance), ~ coalesce(.x, 0L)),
                                          pct_misfits = round(100 * n / nrow(M), 1), pct_all = round(100 * n / nrow(d), 2)) |>
    arrange(cause) |> show()
}
tab(F |> filter(ca_fit, Year < 2004), "CA-fitted relations, before 2004")
tab(F |> filter(ca_fit, Year >= 2004), "CA-fitted relations, 2004 on")
tab(F |> filter(!ca_fit), "borrowed relations, all years")

lv <- c("Weight unit, shared by the submission", "Length unit", "Isolated power-of-ten slip (before 2004)",
        "Within the data's own precision", "Offset shared by the submission, not a unit",
        "Count problem obus already flags", "No cause found")
F <- F |> mutate(g = case_when(
  cause == "fits" ~ NA_character_,
  cause == "A. weight unit, shared by the submission" ~ lv[1],
  cause == "A. length unit" ~ lv[2],
  cause == "A. power-of-ten slip in this haul alone" & Year < 2004 ~ lv[3],
  cause %in% c("C. within one scale division", "C. within the data's own precision",
               "D. relation off for these fish (CA, same haul)") ~ lv[4],
  cause == "E. offset shared by the submission" ~ lv[5],
  cause == "B. count problem flagged by obus" ~ lv[6],
  cause == "D. borrowed relation off for the species" ~ "Borrowed relation off",
  .default = lv[7]))
grouped <- function(d, lab) {
  M <- d |> filter(!is.na(g))
  cat("\n--", lab, "(compared", nrow(d), ")\n")
  M |> count(g) |> mutate(pct_misfits = round(100 * n / nrow(M), 1), pct_all = round(100 * n / nrow(d), 2)) |>
    arrange(match(g, lv)) |> show()
}
cat("\nThe causes grouped (chance-level classes fold into 'No cause found'):\n")
grouped(F |> filter(ca_fit, Year < 2004), "CA-fitted, before 2004")
grouped(F |> filter(ca_fit, Year >= 2004), "CA-fitted, 2004 on")
cat("\nthe unit errors since 2004, by survey and country:\n")
F |> filter(ca_fit, Year >= 2004, cause == "A. weight unit, shared by the submission") |>
  group_by(Survey, Country) |>
  summarise(n = n(), years = paste(range(Year), collapse = "-"), factor = paste(sort(unique(round(sub_r))), collapse = "/"),
            .groups = "drop") |> arrange(desc(n)) |> head(6) |> show()
F |> filter(ca_fit, cause == "A. length unit") |> group_by(Survey, Country) |>
  summarise(n = n(), years = paste(range(Year), collapse = "-"), top = names(sort(table(latin), decreasing = TRUE))[1],
            .groups = "drop") |> arrange(desc(n)) |> head(6) |> show()

# ---- 4. The expected-scatter model ------------------------------------------
cat("\n== 4. Expected scatter, CA-fitted relations from 2004 on\n")
Z <- F |> filter(ca_fit, Year >= 2004)
cat("MAD of z:", round(mad(Z$z, na.rm = TRUE), 2), "(below 1: conservative for typical hauls)",
    "; share |z| > 3:", round(100 * mean(abs(Z$z) > 3, na.rm = TRUE), 2), "% (heavy tails)\n")
cat("misfits and no-cause share by predicted weight per fish:\n")
Z |> mutate(g_fish = cut(w_modelled / pmax(n_haul_s, 1e-9), c(0, 1, 3, 10, 30, 100, 1000, Inf))) |>
  group_by(g_fish) |> summarise(n = n(), misfit = round(100 * mean(cause != "fits"), 2),
                                no_cause = round(100 * mean(cause == "H. unexplained"), 2)) |> show()

# ---- 5. Causes tested and rejected, or tiny ----------------------------------
cat("\n== 5. Causes tested\n")
spike <- function(r, tol = 0.03) {
  hit <- sum(abs(r) < tol, na.rm = TRUE)
  bg <- sum(abs(r) > 0.08 & abs(r) < 0.2, na.rm = TRUE) / 0.24 * (2 * tol)
  c(hit = hit, background = round(bg), excess = round(hit - bg))
}
P <- F |> filter(Year >= 2004) |>
  mutate(dur = ifelse(HaulDuration > 0, log10(HaulDuration / 60), NA),
         sfm = ifelse(is.finite(sf_max) & sf_max > 1.5, log10(sf_max), NA))
cat("\n5a. ratio signatures since 2004, all species (spike at 0 against the bins beside it):\n")
bind_rows(
  `weight not raised: lr = log10(SF)`      = spike(P$lr - P$sfm),
  `lengths not raised: lr = -log10(SF)`    = spike(P$lr + P$sfm),
  `per hour: lr = log10(60/dur)`           = spike((P$lr + P$dur)[abs(P$dur) > 0.15]),
  `per hour: lr = log10(dur/60)`           = spike((P$lr - P$dur)[abs(P$dur) > 0.15]),
  `lengths mis-raised: log10(n_haul/TotalNumber)` = spike(P$lr - P$t_tn),
  `SF against CatWgt/SubWgt`               = spike(P$lr - P$t_sfi), .id = "signature") |> show()

left_c <- c("E. offset shared by the submission", "H. unexplained", "B. count problem flagged by obus",
            "A. power-of-ten slip in this haul alone", "A. length and weight unit",
            "B. weights swapped between two species", "G. catch weight wrong (CA fits), cause unknown")
cat("\n5b. per hour among the leftovers since 2004: a step at the twofold line, not a spike\n")
Lh <- F |> filter(ca_fit, cause %in% left_c, Year >= 2004, HaulDuration > 0, abs(log10(HaulDuration / 60)) > 0.15)
cat("  lr - log10(dur/60), 0.02 bins over -0.3..0.3:",
    paste(as.integer(table(cut(Lh$lr - log10(Lh$HaulDuration / 60), seq(-0.3, 0.3, 0.02)))), collapse = " "), "\n")
cat("  durations of the apparent hits:\n")
print(sort(table(Lh$HaulDuration[abs(Lh$lr - log10(Lh$HaulDuration / 60)) < 0.04 |
                                   abs(Lh$lr + log10(Lh$HaulDuration / 60)) < 0.04]), decreasing = TRUE)[1:4])
cat("  before 2004, CEFAS-type x100 and per hour, lr = 2 + log10(dur/60):\n")
Lo <- F |> filter(ca_fit, cause %in% left_c, Year < 2004, HaulDuration > 0, abs(log10(HaulDuration / 60)) > 0.15)
print(spike(Lo$lr - (2 + log10(Lo$HaulDuration / 60)), tol = 0.05))

cat("\n5c. isolated power-of-ten slips (decimal separator, or mixed units), CA-fitted:\n")
G <- F |> filter(ca_fit, abs(lr) > tol, n_len == 0, !sub_unit) |>
  mutate(fr = r2 - round(r2), m = round(r2), hit = m != 0 & abs(fr) < 0.05, plac = abs(abs(fr) - 0.5) < 0.05)
G |> group_by(era = ifelse(Year < 2004, "before 2004", "2004 on")) |>
  summarise(hits = sum(hit), chance = sum(plac), excess = hits - chance) |> show()
G |> filter(Year < 2004) |> group_by(DataType) |> summarise(hits = sum(hit), chance = sum(plac), excess = hits - chance) |> show()
nall <- F |> filter(ca_fit) |> count(Country, name = "compared")
G |> filter(Year < 2004) |> group_by(Country) |> summarise(excess = sum(hit) - sum(plac), .groups = "drop") |>
  left_join(nall, by = "Country") |> mutate(per_10k = round(1e4 * excess / compared, 1)) |>
  arrange(desc(excess)) |> head(6) |> show()

cat("\n5d. obus count flags: flagged share among fits and misfits, and whether the count error predicts the factor\n")
Fc <- F |> filter(ca_fit)
Fc |> group_by(era = ifelse(Year < 2004, "before 2004", "2004 on"), fit = abs(lr) <= tol) |>
  summarise(n = n(), flagged = round(100 * mean(!is.na(cnt_flag)), 2), .groups = "drop") |> show()
fl <- Fc |> filter(cause == "B. count problem flagged by obus")
cat("  corr(lr, log10(n_haul/TotalNumber)):", round(cor(fl$lr, log10(fl$n_haul_s / fl$n_totalnumber), use = "complete.obs"), 2), "\n")

cat("\n5e. swapped weights: same-haul pairs against pairs from different hauls of one survey, year and quarter\n")
mi <- Fc |> filter(abs(lr) > tol) |> select(.id, Survey, Year, Quarter, Valid_Aphia, w_measured, w_modelled)
same <- mi |> inner_join(mi |> select(.id, Valid_Aphia, w_measured, w_modelled), by = ".id", suffix = c("", ".o"),
                         relationship = "many-to-many") |> filter(Valid_Aphia != Valid_Aphia.o)
hauls <- mi |> distinct(.id, Survey, Year, Quarter) |> arrange(.id) |> group_by(Survey, Year, Quarter) |>
  mutate(nxt = lead(.id, default = first(.id))) |> ungroup()
other <- mi |> inner_join(hauls |> select(.id, nxt), by = ".id") |>
  inner_join(mi |> select(.id, Valid_Aphia, w_measured, w_modelled), by = c("nxt" = ".id"), suffix = c("", ".o"),
             relationship = "many-to-many") |> filter(Valid_Aphia != Valid_Aphia.o, .id != nxt)
swr <- function(d) signif(mean(abs(log10(d$w_modelled.o / d$w_measured)) < log10(1.5) &
                                 abs(log10(d$w_modelled / d$w_measured.o)) < log10(1.5)), 3)
cat("  swap rate, same haul:", swr(same), "; different hauls:", swr(other), "\n")
rm(mi, same, hauls, other); invisible(gc())

cat("\n5f. imperial units and other length factors, among misfits (UK against the rest)\n")
Mi <- F |> filter(abs(lr) > tol) |> mutate(uk = Country %in% c("GB", "GB-SCT", "GB-NIR"), post = Year >= 2004)
tg <- c(lb_in_g = log10(453.592), oz_in_g = log10(28.3495), stone_in_g = log10(6350.29),
        lb_in_100g = log10(453.592 / 100), lb_in_10g = log10(453.592 / 10),
        lb_for_kg = log10(1000 / 453.592), kg_for_lb = -log10(1000 / 453.592))
W0 <- Mi |> filter(n_len == 0)
lapply(names(tg), function(k) bind_rows(lapply(c(TRUE, FALSE), function(u)
  data.frame(target = k, group = ifelse(u, "UK", "other"), t(spike((W0$r2 - tg[[k]])[W0$uk == u])))))) |>
  bind_rows() |> show()
cat("  (lb_for_kg and kg_for_lb sit next to the twofold line: their 'excess' appears for every country and era)\n")
lc <- c(`x2` = 2, `x2.54` = 2.54, `x5` = 5, `/2` = 0.5, `/2.54` = 1 / 2.54, `/5` = 0.2)
Lf <- F |> filter(cause %in% c(left_c, "D. borrowed relation off for the species")) |>
  mutate(uk = Country %in% c("GB", "GB-SCT", "GB-NIR"))
res <- list()
for (k in names(lc)) for (m in -1:3) for (u in c(TRUE, FALSE)) {
  d <- Lf |> filter(uk == u, !is.na(dLs), abs(dLs - log10(lc[[k]])) < 0.25)
  t <- d$base_off + d$b * log10(lc[[k]]) + m
  keep <- abs(t) > 0.45
  res[[length(res) + 1]] <- data.frame(factor = k, m = m, group = ifelse(u, "UK", "other"), t(spike((d$lr - t)[keep])))
}
cat("  length factors (36 tests), the largest excesses:\n")
bind_rows(res) |> arrange(desc(excess)) |> head(6) |> show()
cat("  reported weight a multiple of 100 g, fits against leftovers:",
    round(100 * mean(F$w_measured[F$cause == "fits"] %% 100 == 0), 1), "% against",
    round(100 * mean(Lf$w_measured %% 100 == 0), 1), "%\n")
cat("  weights at a field maximum (9999 ... 9999999):", sum(F$w_measured %in% c(9999, 99999, 999999, 9999999)), "\n")

cat("\n5g. congeners: a misfit whose weight and a related species' together fit their lengths\n")
B2 <- F |> select(.id, Valid_Aphia.o = Valid_Aphia, genus.o = genus, family.o = family,
                  w_measured.o = w_measured, w_modelled.o = w_modelled)
Pg <- F |> filter(ca_fit, cause %in% c(left_c, "B. SF disagrees with CatWgt/SubWgt", "B. lengths mis-raised (TotalNumber agrees)")) |>
  select(.id, Valid_Aphia, genus, family, w_measured, w_modelled) |>
  inner_join(B2, by = ".id", relationship = "many-to-many") |> filter(Valid_Aphia != Valid_Aphia.o) |>
  mutate(pair_fit = abs(log10((w_modelled + w_modelled.o) / (w_measured + w_measured.o))) < log10(1.25),
         other_fits = abs(log10(w_modelled.o / w_measured.o)) <= tol,
         rel = case_when(!is.na(genus) & genus == genus.o ~ "same genus",
                         !is.na(family) & family == family.o ~ "same family", .default = "unrelated"))
Pg |> group_by(rel) |> summarise(pairs = n(), both_misfit_and_pair_fits = sum(pair_fit & !other_fits),
                                 rate = signif(mean(pair_fit & !other_fits), 3)) |> show()
rm(B2, Pg); invisible(gc())

cat("\n5h. one weight repeated across sex rows (|lr| = log10(n_sex)), leftovers; chance is the\n",
    "   same window among leftovers with one sex row, which cannot repeat (the factor 2 sits on\n",
    "   the twofold line, so a bare count of hits would be mostly the edge)\n")
Ls <- F |> filter(cause %in% left_c, !is.na(n_sex)) |> mutate(k = pmin(n_sex, 3))
near <- function(lr, t) abs(abs(lr) - log10(t)) < 0.05
lapply(2:3, function(t) {
  base <- mean(near(Ls$lr[Ls$k == 1], t))
  d <- Ls[Ls$k == t, ]
  data.frame(n_sex = t, n = nrow(d), near = sum(near(d$lr, t)), chance = round(nrow(d) * base))
}) |> bind_rows() |> mutate(excess = near - chance) |> show()

# ---- 6. DateofCalculation against the hundredfold error ---------------------
cat("\n== 6. DateofCalculation: one value per HH dataset, and no mark of a fix\n")
ds <- F |> filter(ca_fit) |>
  mutate(upl = as.integer(format(DateofCalculation, "%Y")), unit = cause == "A. weight unit, shared by the submission") |>
  group_by(Survey, Year, Quarter, Country, Platform, Gear, upl) |>
  summarise(n = n(), unit = mean(unit), ok = mean(abs(lr) <= tol), .groups = "drop") |> filter(n >= 20)
ds |> filter(Year < 2004) |> group_by(upl) |>
  summarise(datasets = n(), wrong_unit = sum(unit > 0.5), fit = sum(ok > 0.8)) |> show()
ds |> filter(Year < 2004, Survey == "NS-IBTS") |>
  mutate(state = ifelse(unit > 0.5, "wrong unit", ifelse(ok > 0.8, "fits", "mixed"))) |>
  group_by(Country, state) |>
  summarise(datasets = n(), years = paste(range(Year), collapse = "-"),
            calculated = paste(sort(unique(upl)), collapse = ","), .groups = "drop") |> show()

# ---- 7. Before 2004: the factor per submission -------------------------------
cat("\n== 7. Before 2004, CA-fitted: the factor per submission\n")
F7 <- F |> filter(ca_fit, Year < 2004) |>
  mutate(m = ifelse(cause == "A. weight unit, shared by the submission", round(sub_r), 0))
F7 |> count(m) |> mutate(pct = round(100 * n / sum(n), 1)) |> show()
F7 |> group_by(Survey, Country, Year, Quarter) |>
  summarise(n = n(), m = as.numeric(names(which.max(table(m)))), .groups = "drop") |> filter(n >= 20) |>
  mutate(state = case_when(m == 0 ~ "grams", m == 2 ~ "x100", .default = "other")) |>
  count(Survey, state) |> pivot_wider(names_from = state, values_from = n, values_fill = 0) |> show()
cat("weights that are whole multiples of 100 g, submissions in grams before 2004:",
    round(100 * mean(F7$w_measured[F7$m == 0] %% 100 == 0), 1), "%; from 2004:",
    round(100 * mean(F$w_measured[F$ca_fit & F$Year >= 2004] %% 100 == 0), 1), "%\n")

# ---- 8. The figure -----------------------------------------------------------
Cf <- F |> filter(ca_fit)
d8 <- Cf |> filter(!is.na(g), Year >= 1970) |> count(Year, g) |> left_join(count(Cf, Year, name = "compared"), by = "Year") |>
  mutate(pct = 100 * n / compared, g = factor(g, rev(lv)),
         era = factor(ifelse(Year < 2004, "1970-2003", "2004 on"), c("1970-2003", "2004 on")))
pal <- setNames(c("#257de0", "#f47230", "#6a4ce2", "#00b894", "#f2a600", "#ee7fac", "#9a9a9a"), lv)
p <- ggplot(d8, aes(Year, pct, fill = g)) +
  geom_col(width = 0.85, colour = "white", linewidth = 0.2) +
  facet_wrap(~era, scales = "free", nrow = 1) +
  scale_fill_manual(values = pal, breaks = lv, name = NULL) +
  scale_y_continuous(expand = expansion(c(0, 0.04)), labels = function(x) paste0(x, "%")) +
  labs(x = NULL, y = "share of haul-species comparisons",
       title = "Catch weights more than twofold off their lengths, by cause: species whose relation is fitted from CA",
       subtitle = "Each by the first cause whose exact prediction it meets. Note the two y-scales.") +
  theme_bw(base_size = 11) +
  theme(panel.grid.major.x = element_blank(), panel.grid.minor = element_blank(), legend.position = "bottom",
        legend.key.size = unit(0.4, "cm")) +
  guides(fill = guide_legend(nrow = 3, byrow = TRUE))
# Rscript deletes its tempdir() on exit: set CWU_FIG to keep the file
fig <- Sys.getenv("CWU_FIG", file.path(tempdir(), "catch_weight_causes.png"))
ggsave(fig, p, width = 11, height = 5.6, dpi = 150, bg = "white")
cat("\n== 8. Figure written to", fig, "\n")
