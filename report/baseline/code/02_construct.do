* ==========================================================================
* 02_construct.do : build analysis variables (learner level)
* Input : $clean/baseline_child_clean.dta
* Output: $clean/baseline_child_analysis.dta
* Rule  : nothing is imputed. A derived variable is missing whenever an
*         input it needs is missing.
* ==========================================================================
cap log close
log using "$logs/02_construct.log", replace text

use "$clean/baseline_child_clean.dta", clear

* ---------------------------------------------------------------
* Reference group for standardization: the control group (all control
* schools, in mixed and all-control zones). For pure control only, use
*   local ref "assessed & treat == 0 & mixedz == 0"
* For all assessed learners (no assignment), use  local ref "assessed"
* ---------------------------------------------------------------
local ref "assessed & treat == 0"

* ---------------------------------------------------------------
* 1. Subtasks: short name, score variable, maximum score
*    (maxima from the HFC template and the data: EGRA total 327,
*     EGMA total 96 -- to be confirmed against the stimuli booklet)
* ---------------------------------------------------------------
local egra ph  egra_phonemic_score    10  ///
           let egra_letterid_score    100 ///
           syl egra_syllableid_score  100 ///
           wrd egra_word_score        50  ///
           orf egra_orf_words_correct 54  ///
           rc  egra_rc_score          5   ///
           lcb lc_optb_score          4   ///
           lcc lc_optc_score          4
local egma num  egma_numid_score   20 ///
           disc egma_numdisc_score 10 ///
           miss egma_missnum_score 10 ///
           add1 egma_add1_score    20 ///
           add2 egma_add2_score    5  ///
           sub1 egma_sub1_score    20 ///
           sub2 egma_sub2_score    5  ///
           wp   egma_wp_score      6

* For each subtask (assessed learners only):
*   pct_<s>  = % of items correct (score / max * 100)
*   zero_<s> = 1 if no item correct (the EGRA/EGMA "zero score")
*   z_<s>    = (score - mean of ref group) / sd of ref group, separately
*              within each standard (S3, S4)
foreach domain in egra egma {
    local `domain'_short ""
    tokenize ``domain''
    while "`1'" != "" {
        local s `1'
        local v `2'
        local m `3'
        local `domain'_short ``domain'_short' `s'

        qui count if assessed & `v' > `m' & !missing(`v')
        if r(N) > 0 di as error "`v': " r(N) " values above max `m'"

        gen double pct_`s'  = `v' / `m' * 100 if assessed & !missing(`v')
        char pct_`s'[scorevar] `v'
        char pct_`s'[max] `m'
        gen byte   zero_`s' = (`v' == 0)      if assessed & !missing(`v')
        gen double z_`s'    = .
        forvalues g = 3/4 {
            qui sum `v' if `ref' & child_standard == `g'
            replace z_`s' = (`v' - r(mean)) / r(sd) if assessed & child_standard == `g' & !missing(`v')
        }
        macro shift 3
    }
}
di as text "EGRA subtasks: `egra_short'"
di as text "EGMA subtasks: `egma_short'"

* ---------------------------------------------------------------
* 2. Variable labels (used as row names in the tables)
* ---------------------------------------------------------------
local lab_ph   "Phonemic awareness (initial sound)"
local lab_let  "Letter name identification"
local lab_syl  "Syllable identification"
local lab_wrd  "Familiar word reading"
local lab_orf  "Oral reading fluency (words correct)"
local lab_rc   "Reading comprehension"
local lab_lcb  "Listening comprehension: literal"
local lab_lcc  "Listening comprehension: inference"
local lab_num  "Number identification"
local lab_disc "Number discrimination"
local lab_miss "Missing number"
local lab_add1 "Addition level 1"
local lab_add2 "Addition level 2"
local lab_sub1 "Subtraction level 1"
local lab_sub2 "Subtraction level 2"
local lab_wp   "Word problems"
foreach s in `egra_short' `egma_short' {
    label var pct_`s'  "`lab_`s'' (% correct)"
    char pct_`s'[lab] "`lab_`s''"
    label var zero_`s' "`lab_`s'' (zero score)"
    label var z_`s'    "`lab_`s'' (z, within standard)"
}

* ---------------------------------------------------------------
* 3. Composite indices: SUM of the subtask z-scores, then re-standardized
*    against the ref group within standard. Missing if ANY subtask in the
*    domain is missing (e.g. learners with blank Subtraction L1 have no
*    EGMA index).
* ---------------------------------------------------------------
foreach domain in egra egma {
    local zl ""
    foreach s in ``domain'_short' {
        local zl `zl' z_`s'
    }
    egen _nmiss = rowmiss(`zl')
    egen double _raw = rowtotal(`zl') if assessed & _nmiss == 0
    gen double z_`domain' = .
    forvalues g = 3/4 {
        qui sum _raw if `ref' & child_standard == `g'
        replace z_`domain' = (_raw - r(mean)) / r(sd) if child_standard == `g' & !missing(_raw)
    }
    drop _nmiss _raw
}
label var z_egra "EGRA index (z, within standard)"
label var z_egma "EGMA index (z, within standard)"

* EGRA index without the two listening comprehension subtasks (lcb, lcc),
* built the same way; used to compare districts (Table A5)
local zl ""
foreach s in `egra_short' {
    if !inlist("`s'", "lcb", "lcc") local zl `zl' z_`s'
}
egen _nmiss = rowmiss(`zl')
egen double _raw = rowtotal(`zl') if assessed & _nmiss == 0
gen double z_read = .
forvalues g = 3/4 {
    qui sum _raw if `ref' & child_standard == `g'
    replace z_read = (_raw - r(mean)) / r(sd) if child_standard == `g' & !missing(_raw)
}
drop _nmiss _raw
label var z_read "EGRA index without listening comprehension (z, within standard)"

* ---------------------------------------------------------------
* 4. Oral reading fluency rate: kept as recorded; implausible values
*    are flagged only (not changed), as agreed.
* ---------------------------------------------------------------
gen byte flag_orf_wcpm_gt150 = (egra_orf_wcpm > 150 & !missing(egra_orf_wcpm)) if assessed
label var flag_orf_wcpm_gt150 "ORF > 150 words correct per minute (implausible)"
tab enumid if flag_orf_wcpm_gt150 == 1

* ---------------------------------------------------------------
* 5. Background characteristics (for sample tables and balance)
* ---------------------------------------------------------------
gen age = demo_age
label var age "Age (years)"
gen byte std4 = (child_standard == 4) if !missing(child_standard)
label var std4 "Standard 4"
label var female "Girl"
tab home_lang, gen(lang_)
* lang_* labels follow the home_lang categories
forvalues i = 1/`r(r)' {
    local l : variable label lang_`i'
    local l = subinstr("`l'", "home_lang==", "", .)
    label var lang_`i' "Home language: `l'"
}

* ---------------------------------------------------------------
* 5b. Learner background for descriptive tables and correlates.
*     Strings are kept as delivered; new variables are built from them.
*     "Don't know" is treated as missing.
* ---------------------------------------------------------------
* age relative to official age (entry at 6, so official age = standard + 5)
gen int age_gap = age - (child_standard + 5)
label var age_gap "Years above official age for standard"
gen byte agegrp = 1 if age_gap <= 0
replace agegrp = 2 if age_gap == 1
replace agegrp = 3 if age_gap == 2
replace agegrp = 4 if age_gap >= 3 & !missing(age_gap)
label define agegrp 1 "At or below official age" 2 "1 year over" ///
    3 "2 years over" 4 "3 or more years over", replace
label values agegrp agegrp
label var agegrp "Age relative to official age for standard"
gen byte overage2 = (age_gap >= 2) if !missing(age_gap)
label var overage2 "2 or more years above official age"

* who the learner lives with
gen _g = strtrim(child_guardian)
gen byte guard = 1 if _g == "Parents"
replace guard = 2 if _g == "Grandparent(s)"
replace guard = 3 if inlist(_g, "Aunt/ Uncle", "Sibling(s)", "Other(s)")
label define guard 1 "Parents" 2 "Grandparent(s)" 3 "Other relative or other", replace
label values guard guard
label var guard "Lives with"
gen byte live_parents = (guard == 1) if !missing(guard)
gen byte live_grand   = (guard == 2) if !missing(guard)
label var live_parents "Lives with parents"
label var live_grand   "Lives with grandparent(s)"
drop _g

* mother's literacy
gen _m = strtrim(demo_mother_literacy)
gen byte mother_lit = 1 if _m == "Yes, can read and write"
replace mother_lit = 2 if inlist(_m, "Can read only", "Can write only")
replace mother_lit = 3 if _m == "No, cannot read or write"
replace mother_lit = 4 if inlist(_m, "Don't know", "Not applicable (mother deceased/absent)")
label define mother_lit 1 "Reads and writes" 2 "Reads or writes only" ///
    3 "Cannot read or write" 4 "Don't know / mother absent", replace
label values mother_lit mother_lit
label var mother_lit "Mother's literacy"
gen byte mother_rw = (mother_lit == 1) if inlist(mother_lit, 1, 2, 3)
label var mother_rw "Mother can read and write (if known)"
gen byte mother_absent = (_m == "Not applicable (mother deceased/absent)") if !missing(mother_lit)
label var mother_absent "Mother deceased or absent"
drop _m

* meal skipped (Don't know -> missing)
gen byte meal_skip = demo_meal_skipped if inlist(demo_meal_skipped, 0, 1)
label define yn01 0 "No" 1 "Yes", replace
label values meal_skip yn01
label var meal_skip "Skipped a meal"

* dwelling
gen byte roof_finished = (word(strtrim(demo_roof_material), 1) == "Finished") ///
    if inlist(word(strtrim(demo_roof_material), 1), "Natural", "Rudimentary", "Finished")
gen byte floor_finished = (word(strtrim(demo_floor_material), 1) == "Finished") ///
    if inlist(word(strtrim(demo_floor_material), 1), "Natural", "Rudimentary", "Finished")
label var roof_finished  "Finished roof"
label var floor_finished "Finished floor"

* household assets: number owned out of 6 (missing if any is Don't know)
local assets demo_asset_electricity demo_asset_tv demo_asset_stove ///
    demo_asset_iron demo_asset_sofa demo_asset_dairy
egen _na = rowmiss(`assets')
egen asset_count = rowtotal(`assets') if _na == 0
drop _na
label var asset_count "Household assets owned (of 6)"
gen byte assetgrp = min(asset_count, 3) + 1 if !missing(asset_count)
label define assetgrp 1 "None" 2 "1" 3 "2" 4 "3 or more", replace
label values assetgrp assetgrp
label var assetgrp "Household assets owned (of 6)"

tab agegrp child_standard if assessed, col
tab guard if assessed
tab mother_lit if assessed
tab assetgrp if assessed

* store subtask lists so 03_tables.do can read them
char _dta[egra_subtasks] `egra_short'
char _dta[egma_subtasks] `egma_short'

* ---------------------------------------------------------------
* 6. Quick checks
* ---------------------------------------------------------------
sum pct_* if assessed, sep(0)
sum z_egra z_egma if assessed
bysort child_standard: sum z_egra z_egma if assessed

compress
label data "Baseline child assessment, analysis file"
save "$clean/baseline_child_analysis.dta", replace
log close
