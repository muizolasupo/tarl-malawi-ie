* ==========================================================================
* 01_clean.do : clean the de-identified baseline child assessment
* Input : $raw  (CSV, value labels exported as text, e.g. "Yes"/"No")
* Output: $clean/baseline_child_clean.dta  (ALL records kept, incl. assent=0;
*         analysis sample = assessed==1)
* Rule  : nothing is imputed and raw scores are never overwritten. Problems
*         are either set to missing (only clearly impossible values) or
*         flagged (flag_* variables) for the field team to resolve.
* ==========================================================================
cap log close
log using "$logs/01_clean.log", replace text

* ---------------------------------------------------------------
* 1. Import: everything as text first, then convert columns that are
*    fully numeric. Columns that stay text are listed for checking.
* ---------------------------------------------------------------
import delimited using "$raw", clear varnames(1) case(preserve) ///
    bindquote(strict) encoding("utf-8") stringcols(_all)
quietly destring _all, replace
ds, has(type string)
di as text "Variables still stored as text after destring:"
di as result "`r(varlist)'"

isid key
count
local n_raw = r(N)

* ---------------------------------------------------------------
* 2. Dates
* ---------------------------------------------------------------
gen survey_dt = date(survey_date, "DMY")
format survey_dt %td
label var survey_dt "Assessment date"
gen double start_tc = clock(starttime, "DMYhms")
format start_tc %tc
gen dob = date(demo_dob, "DMY")
format dob %td

gen byte flag_no_date = missing(survey_dt)
label var flag_no_date "survey_date blank (not filled)"
list key enumid emis starttime if flag_no_date, noobs

* ---------------------------------------------------------------
* 3. Yes/No questions -> 1/0 (Don't know = .d)
* ---------------------------------------------------------------
label define yesno 0 "No" 1 "Yes" .d "Don't know", replace
foreach v in assent confirmed_sch_details demo_dob_known demo_meal_skipped ///
    demo_asset_electricity demo_asset_tv demo_asset_stove demo_asset_iron ///
    demo_asset_sofa demo_asset_dairy {
    cap confirm string variable `v'
    if !_rc {
        gen byte _t = 1 if strtrim(`v')=="Yes"
        replace _t = 0 if strtrim(`v')=="No"
        replace _t = .d if strtrim(`v')=="Don't know"
        qui count if missing(_t) & _t!=.d & strtrim(`v')!=""
        if r(N) > 0 di as error "`v': " r(N) " values not Yes/No/Don't know"
        local lab : variable label `v'
        drop `v'
        rename _t `v'
        label var `v' "`lab'"
        label values `v' yesno
    }
}

gen byte assessed = (assent==1)
label var assessed "Assent given, assessment conducted (analysis sample)"

gen byte flag_sch_not_confirmed = (confirmed_sch_details==0)
label var flag_sch_not_confirmed "Enumerator did not confirm school details"
list key enumid emis if flag_sch_not_confirmed, noobs

gen byte female = (strtrim(child_sex)=="G") if inlist(strtrim(child_sex),"B","G")
label var female "Learner is a girl"

* ---------------------------------------------------------------
* 4. District: a few records have it blank. District is a school
*    attribute, so take it from other records of the SAME school (EMIS).
*    Schools with no district on any record stay missing (flagged).
* ---------------------------------------------------------------
replace district = strtrim(district)
gen byte flag_district_from_emis = (district=="")
bysort emis (district): replace district = district[_N] if district==""
replace flag_district_from_emis = 0 if district==""
* check no school has two different districts (after the fill, blanks
* remain only where the whole school is blank, so first = last if consistent)
bysort emis (district): gen byte _conf = (district[1] != district[_N])
qui count if _conf
if r(N) > 0 {
    di as error "Schools with more than one district:"
    list emis district if _conf, sepby(emis)
}
drop _conf
gen byte flag_no_district = (district=="")
label var flag_district_from_emis "District taken from same-EMIS records"
label var flag_no_district "District unknown for this school"
list key emis if flag_no_district, noobs
encode district, gen(district_n)
label var district_n "District"

* ---------------------------------------------------------------
* 5. Consistency between child_id and other fields
*    child_id = emis-std#-Strm?-sex-line. EMIS / standard are kept as
*    recorded in their own variables; mismatches are only flagged.
* ---------------------------------------------------------------
replace child_id = strtrim(child_id)
gen cid_emis = real(substr(child_id, 1, strpos(child_id, "-") - 1))
gen cid_std  = real(substr(child_id, strpos(child_id, "std") + 3, 1))
gen byte flag_emis_vs_childid = (cid_emis != emis)
gen byte flag_std_vs_childid  = (cid_std != child_standard)
label var flag_emis_vs_childid "EMIS differs from child_id prefix"
label var flag_std_vs_childid  "Standard differs from child_id"
list key child_id emis child_standard if flag_emis_vs_childid | flag_std_vs_childid, noobs
drop cid_emis cid_std

* ---------------------------------------------------------------
* 6. Duplicate child_id among ASSESSED learners. (A declined child and
*    the replacement on the same register line share a child_id; that is
*    expected and not counted here.) Both records are kept and flagged.
* ---------------------------------------------------------------
duplicates tag child_id if assessed, gen(flag_dup_childid)
replace flag_dup_childid = 0 if missing(flag_dup_childid)
replace flag_dup_childid = (flag_dup_childid > 0)
label var flag_dup_childid "child_id repeated among assessed learners"
list key child_id enumid emis survey_dt grand_total_score if flag_dup_childid, sepby(child_id) noobs

* ---------------------------------------------------------------
* 7. Age: demo_age = 0 is impossible -> missing (flagged)
* ---------------------------------------------------------------
gen byte flag_age0 = (demo_age==0)
replace demo_age = . if demo_age==0
gen byte flag_age_outside_6_20 = !inrange(demo_age, 6, 20) & !missing(demo_age)
label var flag_age0 "demo_age recorded as 0 (set to missing)"
label var flag_age_outside_6_20 "Age outside 6-20"

* ---------------------------------------------------------------
* 8. Home language: recode the "Other (specify)" spellings
* ---------------------------------------------------------------
gen _o = lower(strtrim(demo_lang_other))
gen byte home_lang = .
replace home_lang = 1 if demo_lang=="Chichewa"
replace home_lang = 2 if demo_lang=="Tumbuka"
replace home_lang = 3 if demo_lang=="Yao"
replace home_lang = 7 if demo_lang=="Other (specify)"
replace home_lang = 4 if home_lang==7 & regexm(_o, "khonde|konde|gonde|nkhode")
replace home_lang = 5 if home_lang==7 & regexm(_o, "ndal|ndai")
replace home_lang = 6 if home_lang==7 & regexm(_o, "nyak|nyach|nyat|yakyus|naqus|kiyak")
label define home_lang 1 "Chichewa" 2 "Tumbuka" 3 "Yao" 4 "Nkhonde/Ngonde" ///
    5 "Ndali" 6 "Nyakyusa" 7 "Other", replace
label values home_lang home_lang
label var home_lang "Home language (Other recoded)"
drop _o
tab demo_lang_other if home_lang==7, sort

* ---------------------------------------------------------------
* 9. Timing variables
*    (a) negative time spent = device clock error -> missing
*    (b) letter ID / syllable ID / word reading: the form computes time on
*        task as 60 - time remaining, but time remaining goes up to ~119,
*        so time on task and the per-minute rates may not be valid. The
*        rates are KEPT as delivered and flagged; they are not reported
*        until the timer setting is confirmed. *_score is used instead.
* ---------------------------------------------------------------
foreach v of varlist *_time_spent_sec {
    cap confirm numeric variable `v'
    if !_rc {
        qui count if `v' < 0
        if r(N) > 0 di as text "`v': " r(N) " negative -> missing"
        replace `v' = . if `v' < 0
    }
}
foreach t in egra_letterid egra_syllableid egra_word {
    gen byte flag_timer_`t' = (`t'_time_remaining > 60 & !missing(`t'_time_remaining))
    label var flag_timer_`t' "`t': time remaining > 60 (timer mismatch)"
    qui count if flag_timer_`t'
    di as text "`t': " r(N) " records with time remaining > 60"
}
notes egra_letterid_clpm: kept as delivered; not reported until timer setting is confirmed
notes egra_syllableid_cspm: kept as delivered; not reported until timer setting is confirmed
notes egra_word_cwpm: kept as delivered; not reported until timer setting is confirmed

* ---------------------------------------------------------------
* 10. Summary of what was flagged
* ---------------------------------------------------------------
di as text _n "Raw records: `n_raw'"
count if assessed
di as text "Assessed (analysis sample): " r(N)
foreach f of varlist flag_* {
    qui count if `f'==1
    di as text %-28s "`f'" as result %6.0f r(N)
}

compress
label data "Baseline child assessment, cleaned from 05_10_26 DE_IDD"
save "$clean/baseline_child_clean.dta", replace
log close
