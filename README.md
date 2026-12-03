# TaRL-Informed Remediation in Malawi: baseline report code

Stata code for the baseline report of the randomised evaluation of TaRL-informed
remediation in Karonga and Machinga (Standards 3 and 4, 380 schools). The code
cleans the baseline child assessment and the school survey, builds the learning
indices, and produces every table and figure in the baseline report, in Word and
LaTeX.

The results are preliminary: they use the 05_10_26 data delivery and will be
rerun on the final data.

## Data

The data are **not** in this repository. They are de-identified, but they
concern minors and are shared only within the research team. Place these files
in the project folder (the folder that contains `code/`):

| File | Content |
|---|---|
| `05_10_26_Child Assessment Baseline Survey_DE_IDD.csv` | Child assessment, one row per sampled learner |
| `school_randomization_IE_completion.xlsx` | Assignment list: 380 schools, zone, zone type, arm, administrative variables |
| `School_Characteristics_Baseline_deid.xlsx` | School survey (staff, teacher roster, head teacher beliefs) |
| `corrections.xlsm` | IPA corrections to the school survey (missing EMIS numbers) |

Do not use the `09_11_26 ... WIDE.csv` file: it contains names and phone
numbers.

## How to run

1. Put the data files and the `code/` folder in one project folder.
2. In Stata, `cd` into the project folder and run `do code/00_master.do`
   (or add a line with your username and path near the top of `00_master.do`).
3. Requires Stata 18 (for `putdocx`) and Stata/SE or MP: the school survey file
   has about 12,400 columns. The whole pipeline runs in a few minutes.

`data_clean/` and `output/` are created automatically. To update with a new
data delivery, change only `global raw` (and, if needed, the other file names)
in `00_master.do`.

## Code

| Do-file | What it does |
|---|---|
| `00_master.do` | Sets paths, checks that the data files exist, runs the steps below in order |
| `01_clean.do` | Cleans the child assessment; merges the assignment list on EMIS; flags problems |
| `01b_school.do` | Cleans the school survey; applies IPA's EMIS corrections; one record per school |
| `02_construct.do` | Builds subtask scores, zero-score indicators, z-scores, EGRA and EGMA indices, learner characteristics |
| `03_tables.do` | Produces all tables and figures (Word file and one LaTeX file per table) |

Rules followed throughout: nothing is imputed; raw values are never
overwritten; values are set to missing only when clearly impossible (for
example age 0); other problems are kept and flagged in `flag_*` variables.

## Outputs

Written to `output/`: `baseline_learner_tables.docx` (all tables), figure PNGs,
logs in `output/logs/`, and LaTeX tables in `output/tex/`. In Overleaf, the
`.tex` files go in `tables/` and the PNGs in `figures/`, and each is included
with `\input{tables/<name>}`.

| LaTeX file | Content |
|---|---|
| `t1` | Sample achieved by district |
| `t2` | Learner characteristics (with Machinga minus Karonga differences) |
| `t3`, `t4` | EGRA and EGMA: mean items correct by subtask, by standard and sex |
| `fig1_egra_zero`, `fig2_egma_zero` | Share of learners with a zero score, by subtask |
| `t5` | Intra-cluster correlations and minimum detectable effects |
| `t6` | Coverage of the assignment list by arm |
| `t7` | Baseline balance, treatment vs control |
| `t8` | School staff and teacher attendance |
| `t9` | Head teacher beliefs and TaRL belief index |
| `tA1` | Balance across zone types |
| `tA2` | Balance within mixed zones |
| `tA3` | Treatment-control differences by assessment date |
| `tA4` | Balance across the four assignment groups |

## Main analysis choices

- **Learning indices.** Each subtask is standardised within standard (S3, S4)
  against the control group (all control schools). The EGRA and EGMA indices
  are the sum of the subtask z-scores, standardised again in the same way; an
  index is missing if any of its subtasks is missing. The reference group is set
  in one line of `02_construct.do` (`local ref`).
- **Timed subtasks.** The four timed EGRA subtasks are reported as items correct,
  not per-minute rates, until IPA confirms the timer setting.
- **Balance and power.** Differences use district (strata) fixed effects and
  standard errors clustered by zone (31 zones). Minimum detectable effects use
  a three-level model (zone, school, learner) applied to the actual assignment.
- **School survey.** Where a school has two submissions, the later one is kept
  (to be confirmed by IPA). Codes 99 (don't know) and 888 (other) are treated as
  missing, except in the belief agreement indicators, where don't know counts
  as not agreeing.

## Open items (to be confirmed by IPA or the team)

- Final learner data delivery (all tables to be rerun).
- Timer setting for the timed EGRA subtasks.
- Whether listening comprehension belongs in the EGRA index (it is currently
  included, as in IPA's `egra_lc_total_score`).
- School survey: duplicate submissions, staff counts versus administrative data.
- Poverty index (method to follow the Zambia evaluation).

## Contact

Ming Wu (University at Buffalo), data analysis. Report: Muiz Olasupo, Ming Wu,
Esme Kadzamira and Todd Pugatch.
