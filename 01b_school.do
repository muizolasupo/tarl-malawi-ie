* ==========================================================================
* 01b_school.do : school survey (head teacher interview, staff records,
*                 teacher roster) -> one record per school
* Input : $school (School_Characteristics_Baseline_deid.xlsx)
*         $corr   (corrections.xlsm: IPA corrections, sheet "other corrections")
*         $clean/school_assignment.dta (written by 01_clean.do)
* Output: $clean/school_survey.dta
* Same rules as the learner data: nothing imputed, raw values kept (new
* variables carry the prefix sv_), problems flagged. Only the variables
* used here are kept right after import, so the saved file contains no
* names or phone numbers.
* Open items, to be confirmed by IPA:
*   - EMIS missing in the export: filled from IPA's corrections file
*     (matched on the submission KEY); any still missing are left out
*   - schools with two submissions: the later one is kept
* Codes from the SurveyCTO form (School_Characteristics_Baseline_Survey.xlsx):
*   99 = not sure / don't know, 888 = other (treated as missing here);
*   location 1 most rural, 2 rural, 3 semi-urban, 4 urban;
*   beliefs 1 strongly disagree ... 5 strongly agree.
*   rv_n_headteachers counts DEPUTY head teachers; rv_staff_per_school
*   = deputy heads + section heads + teachers + SNE teachers (head
*   teacher not counted); rv_female_staff_share = female staff / that total.
*   Belief items: sv_htb_* (1 to 5, other codes missing) and sv_ag_htb_*
*   (1 = agree or strongly agree, 0 otherwise) are used in Table 9.
* ==========================================================================
cap log close
log using "$logs/01b_school.log", replace text

* the file has about 12,400 columns (one set per roster teacher)
clear
cap set maxvar 13000
if _rc {
    di as error "This file needs set maxvar 13000 (Stata/SE or Stata/MP)."
    exit 908
}
import excel using "$school", firstrow clear
keep KEY emis survey_date district zone starttime duration ht_consent ///
    rv_* teachers_count total_teachers htb_* tr_present_*
destring emis duration rv_* teachers_count total_teachers htb_* tr_present_*, replace
qui count
di as text "School survey records: " r(N)

* ---------------------------------------------------------------
* 1. Dates
* ---------------------------------------------------------------
cap confirm string variable survey_date
if !_rc gen sv_date = date(survey_date, "MDY")
else gen sv_date = survey_date
format sv_date %td
cap confirm string variable starttime
if !_rc gen double sv_start = clock(starttime, "MDYhms")
else gen double sv_start = starttime
format sv_start %tc
qui count if missing(sv_start)
if r(N) > 0 di as error r(N) " records with start time not read"
label var sv_date  "School survey date"
label var sv_start "School survey start time"

* ---------------------------------------------------------------
* 2. EMIS corrections from IPA, records without EMIS, repeated submissions
* ---------------------------------------------------------------
* IPA corrections (sheet "other corrections"): rows with variable emis and
* action replace give the EMIS for a submission KEY. Only blank EMIS are
* filled; a correction that would change a recorded EMIS is only reported.
preserve
    cap import excel using "$corr", sheet("other corrections") firstrow clear allstring
    if _rc {
        di as error "Could not read $corr (sheet other corrections)."
        di as error "If Stata cannot open .xlsm, save a copy as .xlsx and change global corr."
        exit 603
    }
    keep if strtrim(variable) == "emis" & strtrim(action) == "replace"
    keep key newvalue
    rename (key newvalue) (KEY emis_ipa)
    destring emis_ipa, replace
    duplicates drop
    isid KEY
    tempfile corr
    save `corr'
restore
merge m:1 KEY using `corr', keep(master match)
qui count if _merge == 3 & !missing(emis) & emis != emis_ipa
if r(N) > 0 {
    di as error r(N) " corrections would change a recorded EMIS (not applied):"
    list KEY emis emis_ipa if _merge == 3 & !missing(emis) & emis != emis_ipa, noobs
}
gen byte flag_sv_emis_ipa = (_merge == 3 & missing(emis))
label var flag_sv_emis_ipa "EMIS filled from IPA corrections file"
replace emis = emis_ipa if flag_sv_emis_ipa
qui count if flag_sv_emis_ipa
local n_corr = r(N)
di as text "EMIS filled from IPA corrections: `n_corr'"
drop _merge emis_ipa

qui count if missing(emis)
local n_noemis = r(N)
di as text "Records without EMIS (left out): `n_noemis'"
tab zone if missing(emis), missing
bysort emis (sv_start): gen byte sv_nsub = _N if !missing(emis)
label var sv_nsub "Submissions for this EMIS"
qui levelsof emis if sv_nsub > 1 & !missing(sv_nsub), local(dupl)
local n_dup : word count `dupl'
di as text "Schools with more than one submission: `n_dup' (`dupl')"
list emis zone starttime total_teachers if sv_nsub > 1 & !missing(sv_nsub), noobs sepby(emis)
* keep the later submission
bysort emis (sv_start): drop if _n < _N & !missing(emis)
drop if missing(emis)
gen byte flag_sv_dup = (sv_nsub > 1)
label var flag_sv_dup "School had more than one submission (later one kept)"
isid emis

* ---------------------------------------------------------------
* 3. Staff (as recorded) and teacher attendance (roster)
* ---------------------------------------------------------------
gen sv_staff    = rv_staff_per_school
gen sv_head     = rv_n_headteachers
gen sv_sechead  = rv_n_sectionheads
gen sv_teachers = rv_n_teachers
gen sv_sne      = rv_n_sne
gen sv_female   = rv_n_female_staff
gen sv_fshare   = rv_female_staff_share
label var sv_staff    "Total staff"
label var sv_head     "Deputy head teachers"
label var sv_sechead  "Section heads"
label var sv_teachers "Teachers"
label var sv_sne      "SNE teachers"
label var sv_female   "Female staff"
label var sv_fshare   "Female staff share"

* roster: one tr_present_j per teacher (1 present, 0 absent)
foreach v of varlist tr_present_* {
    qui count if !missing(`v') & !inlist(`v', 0, 1)
    if r(N) > 0 di as error "`v': " r(N) " values other than 0/1"
}
egen sv_roster  = rownonmiss(tr_present_*)
egen sv_present = rowtotal(tr_present_*), missing
gen sv_tpresent = sv_present / sv_roster if sv_roster > 0
label var sv_roster   "Teachers on the roster"
label var sv_present  "Teachers present on the day of the visit"
label var sv_tpresent "Share of roster teachers present"
drop tr_present_*

* programmes as reported in the survey (0/1 only; 99 = missing)
gen byte sv_feeding = rv_feeding_prog if inlist(rv_feeding_prog, 0, 1)
gen byte sv_befit   = rv_befit_prog   if inlist(rv_befit_prog, 0, 1)
gen byte sv_dshift  = rv_double_shift if inlist(rv_double_shift, 0, 1)
label var sv_feeding "School feeding (school survey)"
label var sv_befit   "BeFIT (school survey)"
label var sv_dshift  "Double shift (school survey)"

* head teacher beliefs: 1 to 5 kept, other codes missing
foreach v of varlist htb_* {
    gen byte sv_`v' = `v' if inrange(`v', 1, 5)
    * agree: 1 if agree or strongly agree (4, 5), 0 otherwise including
    * don't know (99); blank answers stay missing
    gen byte sv_ag_`v' = inlist(`v', 4, 5) if !missing(`v')
}

* consistency checks (flags only)
* in the form, total staff = deputy heads + section heads + teachers + SNE
* teachers (the head teacher is not counted)
gen byte flag_sv_staffsum = !missing(sv_staff) & (sv_staff != sv_head + sv_sechead + sv_teachers + sv_sne)
label var flag_sv_staffsum "Total staff differs from deputy heads + section heads + teachers + SNE"
gen byte flag_sv_fshare = (sv_fshare > 1 & !missing(sv_fshare))
label var flag_sv_fshare "Female staff exceed total staff (share above 1)"
gen byte flag_sv_roster = !missing(total_teachers) & (sv_roster != total_teachers)
label var flag_sv_roster "Roster length differs from total_teachers"
gen byte flag_sv_staff_roster = !missing(sv_staff) & (sv_staff != sv_roster)
label var flag_sv_staff_roster "Total staff differs from roster length"
sum sv_staff sv_head sv_sechead sv_teachers sv_sne sv_fshare sv_roster sv_tpresent
tab1 flag_sv_*

* ---------------------------------------------------------------
* 4. Link to the assignment list
* ---------------------------------------------------------------
merge 1:1 emis using "$clean/school_assignment.dta", ///
    keepusing(treat rl_district rl_zone sch_feeding sch_befit sch_dshift)
gen byte flag_sv_not_in_list = (_merge == 1)
label var flag_sv_not_in_list "EMIS not in the assignment list"
qui count if _merge == 2
di as text "Schools on the assignment list without a school survey: " r(N)
tab treat _merge if _merge != 1, missing
keep if _merge != 2
drop _merge
* survey vs assignment list (for information; the list is used in the tables)
tab sv_feeding sch_feeding, missing
tab sv_befit sch_befit, missing
tab sv_dshift sch_dshift, missing
gen byte flag_sv_zone = (strupper(strtrim(zone)) != strupper(strtrim(rl_zone))) if rl_zone != ""
label var flag_sv_zone "Zone in the survey differs from the assignment list"
tab flag_sv_zone
drop treat rl_district rl_zone sch_feeding sch_befit sch_dshift

rename (district zone) (sv_district sv_zone)
char _dta[n_noemis] `n_noemis'
char _dta[n_dup] `n_dup'
char _dta[n_corr] `n_corr'
compress
label data "School survey, one record per school (from School_Characteristics_Baseline_deid.xlsx)"
save "$clean/school_survey.dta", replace
log close
