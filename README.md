# TaRL-Informed Remediation in Malawi: Impact Evaluation

Randomised evaluation of TaRL-informed remediation for Standard 3 and 4
learners in Karonga and Machinga, Malawi (FCDO SCALE programme).
380 schools in 31 zones: 220 treatment, 160 comparison.

## Team

| Name | Role |
|---|---|
| Todd Pugatch (University at Buffalo) | PI, supervision |
| Esme Kadzamira (University of Malawi) | PI |
| Muiz Olasupo (University at Buffalo) | Writing and reporting lead |
| Ming Wu (University at Buffalo) | Data analysis lead |

Fieldwork partner: IPA Malawi. Implementing partners: MoEST, VVOB, TaRL Africa.

## Folders

| Folder | Contents |
|---|---|
| `code/baseline/` | Cleaning, construction and tables for the baseline |
| `code/endline/` | Endline code (2027) |
| `code/power/` | Power calculations |
| `data/` | Not tracked by git. See `data/README.md` |
| `output/` | Tables, figures and logs written by the code |
| `report/baseline/` | Baseline report (LaTeX) |
| `instruments/` | SurveyCTO forms and codebooks |
| `docs/` | Project documents. See `docs/README.md` |

## How to run

1. Clone the repository.
2. Put the raw data in `data/raw/` and the admin files in `data/admin/`
   (see `data/README.md` for where to get them).
3. In Stata 18, open the repository folder and run `do code/00_master.do`.

Outputs go to `output/`. The report is compiled from `report/baseline/main.tex`.

## Rules

- Never commit data, even de-identified files.
- Do not edit files in `data/raw/`. All changes happen in code.
- Each round of data gets its own code folder.
- Write short commit messages that say what changed, for example
  `Add EGRA tables by subtask`.

## Status

| Item | Status |
|---|---|
| Baseline fieldwork | Ongoing (Sep to Nov 2026) |
| Baseline cleaning | Draft (`01_clean.do`) |
| Baseline report | Draft; results sections pending |
| Pre-analysis plan | Not started |
| Endline | June 2027 |
