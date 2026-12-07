* ==========================================================================
* Malawi TaRL RCT -- Baseline report: data processing and tables
* 00_master.do : set paths, then run each step in order.
*
* HOW TO RUN
*   1. Put the project folder anywhere. It must contain:
*        code/  (these do-files)
*        05_10_26_Child Assessment Baseline Survey_DE_IDD.csv  (raw data)
*        school_randomization_IE_completion.xlsx  (assignment list)
*        School_Characteristics_Baseline_deid.xlsx  (school survey)
*        corrections.xlsm  (IPA corrections to the school survey)
*      data_clean/ and output/ are created automatically.
*   2. Either add a line for your username below, or in Stata first
*      cd into the project folder and then run:  do code/00_master.do
*   3. Outputs: output/baseline_learner_tables.docx (all tables in Word),
*      output/tex/ (one LaTeX file per table for the report), figure PNGs in
*      output/, and logs in output/logs/. Requires Stata 18 (putdocx) and Stata/SE or MP
*      (the school survey file has about 12,400 columns).
* To update with a new data delivery: change ONLY the global raw below.
* ==========================================================================
clear all
set more off
version 18

* project folder: one line per user; otherwise the current folder
if "`c(username)'" == "ming" global root "/Users/ming/Desktop/Baseline Report"
else global root "`c(pwd)'"
* (example for a collaborator)
* if "`c(username)'" == "todd" global root "C:/Users/todd/Box/Malawi TaRL/Baseline"

global raw    "$root/05_10_26_Child Assessment Baseline Survey_DE_IDD.csv"
global assign "$root/school_randomization_IE_completion.xlsx"
global school "$root/School_Characteristics_Baseline_deid.xlsx"
global corr   "$root/corrections.xlsm"
foreach f in raw assign school corr {
    cap confirm file "${`f'}"
    if _rc {
        di as error "File not found: ${`f'}"
        di as error "Set global root to the project folder (see HOW TO RUN above)."
        exit 601
    }
}

global code   "$root/code"
global clean  "$root/data_clean"
global out    "$root/output"
global logs   "$root/output/logs"
cap mkdir "$clean"
cap mkdir "$out"
cap mkdir "$logs"

do "$code/01_clean.do"
do "$code/01b_school.do"
do "$code/02_construct.do"
do "$code/03_tables.do"
