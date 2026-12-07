* ==========================================================================
* 03_tables.do : baseline report tables -> one Word file + LaTeX files
* Input : $clean/baseline_child_analysis.dta
* Output: $out/baseline_learner_tables.docx  (+ figure PNGs in $out)
*         and LaTeX versions in $out/tex (one .tex file per table/figure)
*   Table 1   Sample achieved                 (did we get the sample?)
*   Table 2   Learner characteristics         (who are the learners?)
*   Table 3   EGRA by subtask                 (where do they start?)
*   Table 4   EGMA by subtask
*   Figure 1  EGRA zero-score rates
*   Figure 2  EGMA zero-score rates
*   Table 5   ICC and MDE allowing for zone effects (does the design hold?)
*   Table 6   Coverage of the assignment list     (did we reach every arm?)
*   Table 7   Balance, treatment vs control        (are the arms balanced?)
*   Table 8   School staff and teacher attendance (school survey)
*   Table 9   Head teacher beliefs (school survey)
*   Table A1  Balance across zone types (stage 1 of the randomization)
*   Table A2  Balance within mixed zones (stage 2 of the randomization)
*   Table A3  Treatment-comparison differences by assessment date
*   Table A4  Balance across the four assignment groups
*   Table A5  Learning outcomes by district
* All numbers in the notes are computed from the data.
* ==========================================================================
cap log close
log using "$logs/03_tables.log", replace text

use "$clean/baseline_child_analysis.dta", clear
qui count if assessed == 0
local nrefuse = r(N)
* schools with a refusal: smallest number of assessed learners there
bysort emis: egen _nref = total(assessed == 0)
bysort emis: egen _nass = total(assessed)
local refnote ""
qui sum _nass if _nref > 0 & assessed == 0
if `nrefuse' > 0 local refnote ". In the schools concerned, at least `r(min)' learners were assessed"
drop _nref _nass
keep if assessed

* school survey (01b_school.do): staff and teacher attendance
merge m:1 emis using "$clean/school_survey.dta", keepusing(sv_*) keep(master match) gen(_msv)
gen byte has_sv = (_msv == 3)
drop _msv
preserve
    use "$clean/school_survey.dta", clear
    local n_noemis : char _dta[n_noemis]
    local n_dup : char _dta[n_dup]
    local n_corr : char _dta[n_corr]
restore

label define std_lab 3 "Standard 3" 4 "Standard 4", replace
label values child_standard std_lab
label define sex_lab 0 "Boys" 1 "Girls", replace
label values female sex_lab

gen dist = district
replace dist = "District unknown" if dist == ""
gen byte mach = (district == "Machinga") if inlist(district, "Karonga", "Machinga")

local cond1 `"dist == "Karonga""'
local cond2 `"dist == "Machinga""'
local cond3 `"dist == "District unknown""'
local cond4 "1 == 1"
local dname1 "Karonga"
local dname2 "Machinga"
local dname3 "District unknown"
local dname4 "Total"

bysort emis: gen int _nsch = _N
bysort emis: gen byte _schtag = (_n == 1)
qui levelsof emis if dist == "District unknown", local(unk_emis)

* ---------------------------------------------------------------
* helpers
* ---------------------------------------------------------------
cap program drop _msd
program define _msd, rclass
    * "mean (sd)" as text
    syntax varname [if] [, Dec(integer 1)]
    qui sum `varlist' `if'
    if r(N) == 0 {
        return local s ""
        exit
    }
    local mu = r(mean)
    local sd = r(sd)
    * show tiny rounding noise (e.g. -1e-17) as 0, not -0.00
    if abs(`mu') < 0.5 * 10^(-`dec') local mu = 0
    return local s = strtrim(string(`mu', "%9.`dec'f")) + " (" + strtrim(string(`sd', "%9.`dec'f")) + ")"
end

cap program drop _diff
program define _diff, rclass
    * OLS of outcome on a 0/1 group indicator, SE clustered by school
    syntax varname [if], by(varname) [Dec(integer 1)]
    qui reg `varlist' `by' `if', vce(cluster emis)
    local b  = _b[`by']
    local se = _se[`by']
    local p  = 2 * ttail(e(df_r), abs(`b' / `se'))
    local st = cond(`p' < .01, "***", cond(`p' < .05, "**", cond(`p' < .1, "*", "")))
    return local s = strtrim(string(`b', "%9.`dec'f")) + "`st' (" + strtrim(string(`se', "%9.`dec'f")) + ")"
end

cap program drop _pct
program define _pct, rclass
    * share (in %) of a 0/1 variable, as text
    syntax varname [if]
    qui sum `varlist' `if'
    if r(N) == 0 return local s ""
    else return local s = strtrim(string(100 * r(mean), "%9.1f"))
end

cap program drop _rule
program define _rule
    * lines under the header row and under the last row
    args tname lastrow
    putdocx table `tname'(1, .), border(top) border(bottom)
    putdocx table `tname'(`lastrow', .), border(bottom)
end

cap program drop _mde
program define _mde, rclass
    * MDE for a clustered design (in SD of the outcome)
    args J m rho P R2 zz
    return scalar mde = `zz' * sqrt((`rho' + (1 - `rho') / `m') * (1 - `R2') / (`P' * (1 - `P') * `J'))
end

* ---------------------------------------------------------------
* LaTeX output: every table is also written to $out/tex/<name>.tex
* (threeparttable + tabularx + booktabs), each figure to
* $out/tex/<figure>.tex. The wrappers below write each cell to Word
* and remember it for the .tex file, so both always show the same
* numbers. In Overleaf, upload the .tex files in output/tex to a folder
* tables, the figure PNGs to a folder figures, then \input{tables/t1} etc.
* ---------------------------------------------------------------
cap mkdir "$out/tex"
global TXCUR ""
global TXFIG ""
global TXTTL ""

cap program drop _texesc
program define _texesc, rclass
    * escape LaTeX special characters; significance stars as superscripts
    args s
    local s : subinstr local s "%" "\%", all
    local s : subinstr local s "&" "\&", all
    local s : subinstr local s "_" "\_", all
    local s : subinstr local s "#" "\#", all
    local s : subinstr local s "***" "@3@", all
    local s : subinstr local s "**" "@2@", all
    local s : subinstr local s "*" "@1@", all
    local s : subinstr local s "@3@" "\textsuperscript{***}", all
    local s : subinstr local s "@2@" "\textsuperscript{**}", all
    local s : subinstr local s "@1@" "\textsuperscript{*}", all
    return local s `"`s'"'
end

cap program drop _ttl
program define _ttl
    * table or figure title: Word heading text, remembered for LaTeX
    args text
    putdocx text (`"`text'"')
    global TXTTL `"`text'"'
    if substr(`"`text'"', 1, 6) == "Figure" global TXCUR ""
end

cap program drop _newtab
program define _newtab
    * new Word table; LaTeX storage for it is reset
    args t nr nc
    putdocx table `t' = (`nr', `nc'), border(all, nil) layout(autofitcontents)
    cap macro drop TXT_`t'_*
    cap macro drop TXS_`t'_*
    global TXCUR "`t'"
    global TXNR_`t' = `nr'
    global TXNC_`t' = `nc'
end

cap program drop _cell
program define _cell
    * one cell: written to Word and stored for LaTeX
    args t r c text style
    if "`style'" == "" putdocx table `t'(`r', `c') = (`"`text'"')
    else putdocx table `t'(`r', `c') = (`"`text'"'), `style'
    global TXT_`t'_`r'_`c' `"`text'"'
    global TXS_`t'_`r'_`c' "`style'"
end

cap program drop _texout
program define _texout
    * write the stored table as a LaTeX file, in the style of the
    * Samartha midline report: column numbers, means with SD/SE stacked
    * below in parentheses, bold panel headings, bold "Notes:"
    args t note
    local nr = ${TXNR_`t'}
    local nc = ${TXNC_`t'}
    local bs2 = char(92) + char(92)
    local cap `"$TXTTL"'
    local pos = strpos(`"`cap'"', ": ")
    if `pos' > 0 local cap = substr(`"`cap'"', `pos' + 2, .)
    _texesc `"`cap'"'
    local cap `"`r(s)'"'
    _texesc `"`note'"'
    local nt `"`r(s)'"'
    if substr(`"`nt'"', 1, 7) == "Notes: " local nt = "\textbf{Notes:} " + substr(`"`nt'"', 8, .)
    * long or wide tables: smaller font; long tables: single line spacing
    local size = cond(`nc' >= 8 | `nr' >= 20, "\footnotesize", "\small")
    * narrow tables: natural width; wide tables: full width with wrapping
    if `nc' >= 7 {
        local env "tabularx"
        local wd "{\textwidth}"
        local fw "0.25"
        * Table A3 has 8 result columns: narrower first column
        if "`t'" == "tA3" local fw "0.22"
        local cs ">{\raggedright\arraybackslash}p{`fw'\textwidth}"
        forvalues c = 2/`nc' {
            local cs "`cs'>{\centering\arraybackslash}X"
        }
    }
    else {
        local env "tabular"
        local wd ""
        local cs "l"
        forvalues c = 2/`nc' {
            local cs "`cs'c"
        }
    }
    tempname fh
    file open `fh' using "$out/tex/`t'.tex", write replace text
    file write `fh' "% Generated by 03_tables.do on `c(current_date)'. Do not edit by hand: rerun the do-file." _n
    file write `fh' "\begin{table}[htbp]\centering" _n
    file write `fh' "\begin{threeparttable}" _n
    file write `fh' `"\caption{`cap'}\label{tab:`t'}"' _n
    file write `fh' "`size'" _n
    if `nr' >= 20 file write `fh' "\renewcommand{\arraystretch}{0.95}" _n
    if "`t'" == "tA3" file write `fh' "\setlength{\tabcolsep}{2pt}" _n
    file write `fh' `"\begin{`env'}`wd'{`cs'}"' _n
    file write `fh' "\toprule" _n
    * column numbers
    local line ""
    forvalues c = 2/`nc' {
        local line `"`line' & (`=`c'-1')"'
    }
    file write `fh' `"`line' `bs2'"' _n
    local prev ""
    forvalues r = 1/`nr' {
        local c1 `"${TXT_`t'_`r'_1}"'
        local s1 "${TXS_`t'_`r'_1}"
        local rest 0
        forvalues c = 2/`nc' {
            if `"${TXT_`t'_`r'_`c'}"' != "" local rest 1
        }
        local isfoot = inlist(`"`c1'"', "Total", "All treatment", "Learners (N)", "Schools (N)", "Observations", "Joint F test, p-value")
        local wasfoot = inlist(`"`prev'"', "Learners (N)", "Schools (N)", "Observations", "Joint F test, p-value")
        if `r' > 2 & `isfoot' & !`wasfoot' {
            file write `fh' "\midrule" _n
        }
        if `rest' == 0 & strpos("`s1'", "italic") > 0 {
            if `wasfoot' file write `fh' "\midrule" _n
            _texesc `"`c1'"'
            file write `fh' `"\multicolumn{`nc'}{l}{\textbf{`r(s)'}} `bs2'"' _n
        }
        else {
            local top ""
            local bot ""
            local hasbot 0
            forvalues c = 1/`nc' {
                _texesc `"${TXT_`t'_`r'_`c'}"'
                local x `"`r(s)'"'
                * leading minus as a proper minus sign, so it never breaks
                if length(`"`x'"') > 1 & substr(`"`x'"', 1, 1) == "-" & strpos("0123456789.", substr(`"`x'"', 2, 1)) > 0 {
                    local x = "\textminus{}" + substr(`"`x'"', 2, .)
                }
                * "estimate (sd or se)": estimate on this line, (sd/se) below
                local b ""
                if `c' > 1 & `r' > 1 {
                    local p = strrpos(`"`x'"', " (")
                    if `p' > 0 & substr(`"`x'"', -1, 1) == ")" {
                        local b = substr(`"`x'"', `p' + 1, .)
                        local x = substr(`"`x'"', 1, `p' - 1)
                        local hasbot 1
                    }
                }
                if `c' == 1 {
                    local top `"`x'"'
                    local bot ""
                }
                else {
                    local top `"`top' & `x'"'
                    local bot `"`bot' & `b'"'
                }
            }
            file write `fh' `"`top' `bs2'"' _n
            if `hasbot' file write `fh' `"`bot' `bs2'"' _n
        }
        if `r' == 1 file write `fh' "\midrule" _n
        local prev `"`c1'"'
    }
    file write `fh' "\bottomrule" _n
    file write `fh' "\end{`env'}" _n
    file write `fh' "\begin{tablenotes}[flushleft]\footnotesize" _n
    file write `fh' `"\item `nt'"' _n
    file write `fh' "\end{tablenotes}" _n
    file write `fh' "\end{threeparttable}" _n
    file write `fh' "\end{table}" _n
    file close `fh'
    di as text "LaTeX table written: $out/tex/`t'.tex"
end

cap program drop _figout
program define _figout
    * write a LaTeX figure block for the PNG named in $TXFIG
    args note
    local cap `"$TXTTL"'
    local pos = strpos(`"`cap'"', ": ")
    if `pos' > 0 local cap = substr(`"`cap'"', `pos' + 2, .)
    _texesc `"`cap'"'
    local cap `"`r(s)'"'
    _texesc `"`note'"'
    local nt `"`r(s)'"'
    tempname fh
    file open `fh' using "$out/tex/$TXFIG.tex", write replace text
    file write `fh' "% Generated by 03_tables.do on `c(current_date)'. Do not edit by hand: rerun the do-file." _n
    file write `fh' "\begin{figure}[htbp]\centering" _n
    file write `fh' `"\caption{`cap'}\label{fig:$TXFIG}"' _n
    file write `fh' `"\includegraphics[width=\textwidth]{figures/$TXFIG.png}"' _n
    file write `fh' "\begin{minipage}{\textwidth}\footnotesize" _n
    file write `fh' `"`nt'"' _n
    file write `fh' "\end{minipage}" _n
    file write `fh' "\end{figure}" _n
    file close `fh'
    di as text "LaTeX figure written: $out/tex/$TXFIG.tex"
end

cap program drop _note
program define _note
    * table or figure notes: Word paragraph, then the LaTeX file
    args text
    putdocx text (`"`text'"'), italic
    if "$TXCUR" != "" {
        _texout $TXCUR `"`text'"'
        global TXCUR ""
    }
    else if substr(`"$TXTTL"', 1, 6) == "Figure" & "$TXFIG" != "" {
        _figout `"`text'"'
        global TXFIG ""
    }
end

local rawname = substr("$raw", strrpos("$raw", "/") + 1, .)

putdocx clear
putdocx begin, font("Calibri", 10)
putdocx paragraph, style(Title)
putdocx text ("Baseline learner tables (draft)")
putdocx paragraph
putdocx text ("Data: `rawname', assessed learners. Generated by 03_tables.do on `c(current_date)'; rerun to update. Treatment assignment is from school_randomization_IE_completion.xlsx. Learning indices are standardized within standard against the control group (all control schools). Staff and teacher attendance are from the school survey (School_Characteristics_Baseline_deid.xlsx).")

* ===============================================================
* TABLE 1: sample achieved
* ===============================================================
local jlist ""
forvalues j = 1/4 {
    qui count if `cond`j''
    if r(N) > 0 local jlist `jlist' `j'
}
local nr = 1 + `: word count `jlist''
putdocx paragraph, style(Heading2)
_ttl `"Table 1: Sample achieved"'
_newtab t1 `nr' 11
local c = 0
foreach h in "District" "Schools" "Learners" "S3 girls" "S3 boys" "S4 girls" "S4 boys" "Learners per school (mean)" "Schools with fewer than 10" "Schools with 10" "Schools with more than 10" {
    local ++c
    _cell t1 1 `c' `"`h'"' "bold"
}
local r = 1
foreach j of local jlist {
    local ++r
    _cell t1 `r' 1 `"`dname`j''"' ""
    qui count if _schtag & `cond`j''
    local nsch = r(N)
    _cell t1 `r' 2 `"`nsch'"' ""
    qui count if `cond`j''
    local nl = r(N)
    _cell t1 `r' 3 `"`nl'"' ""
    local c = 3
    foreach g in 3 4 {
        foreach f in 1 0 {
            local ++c
            qui count if `cond`j'' & child_standard == `g' & female == `f'
            local n = r(N)
            _cell t1 `r' `c' `"`n'"' ""
        }
    }
    local mn = strtrim(string(`nl' / `nsch', "%9.1f"))
    _cell t1 `r' 8 `"`mn'"' ""
    qui count if _schtag & `cond`j'' & _nsch < 10
    local n = r(N)
    _cell t1 `r' 9 `"`n'"' ""
    qui count if _schtag & `cond`j'' & _nsch == 10
    local n = r(N)
    _cell t1 `r' 10 `"`n'"' ""
    qui count if _schtag & `cond`j'' & _nsch > 10
    local n = r(N)
    _cell t1 `r' 11 `"`n'"' ""
}
putdocx table t1(`nr', .), border(top)
_rule t1 `nr'
local unknote ""
qui count if dist == "District unknown"
if r(N) > 0 local unknote " District unknown: school EMIS `unk_emis' has no district recorded."
putdocx paragraph
_note `"Notes: Learners who gave assent and were assessed (`nrefuse' sampled learners did not give assent`refnote'). Schools are those with at least one assessed learner; Table 6 shows coverage of the assignment list by arm. The sampling plan was 10 learners per school (5 per standard); an earlier plan had 12. Schools with more than 10 learners to be checked with the field team.`unknote' "'

* ===============================================================
* TABLE 2: learner characteristics
* ===============================================================
gen byte lang_chichewa = (home_lang == 1) if !missing(home_lang)
gen byte lang_tumbuka  = (home_lang == 2) if !missing(home_lang)
gen byte lang_yao      = (home_lang == 3) if !missing(home_lang)
gen byte lang_other    = inrange(home_lang, 4, 7) if !missing(home_lang)

local k1 ""
local k2 "if child_standard == 3"
local k3 "if child_standard == 4"
local k4 "if mach == 0"
local k5 "if mach == 1"
local brows female:p age:m overage2:p live_parents:p mother_rw:p meal_skip:p ///
    asset_count:m floor_finished:p lang_chichewa:p lang_tumbuka:p lang_yao:p lang_other:p
local blab_female        "Girl"
local blab_age           "Age (years)"
local blab_overage2      "2 or more years above official age"
local blab_live_parents  "Lives with parents"
local blab_mother_rw     "Mother can read and write (if known)"
local blab_meal_skip     "Skipped a meal in the past week"
local blab_asset_count   "Household assets owned (of 6)"
local blab_floor_finished "Finished floor"
local blab_lang_chichewa "Home language: Chichewa"
local blab_lang_tumbuka  "Home language: Tumbuka"
local blab_lang_yao      "Home language: Yao"
local blab_lang_other    "Home language: other"
local nr = 1 + `: word count `brows'' + 1

putdocx paragraph, style(Heading2)
_ttl `"Table 2: Learner characteristics"'
_newtab t2 `nr' 7
local c = 0
foreach h in "Characteristic" "All" "Standard 3" "Standard 4" "Karonga" "Machinga" "Difference" {
    local ++c
    _cell t2 1 `c' `"`h'"' "bold"
}
local r = 1
foreach item of local brows {
    local ++r
    local v = substr("`item'", 1, strpos("`item'", ":") - 1)
    local t = substr("`item'", strpos("`item'", ":") + 1, .)
    _cell t2 `r' 1 `"`blab_`v''"' ""
    forvalues k = 1/5 {
        _msd `v' `k`k'', dec(2)
        _cell t2 `r' `=`k'+1' `"`r(s)'"' ""
    }
    * Machinga minus Karonga, standard errors clustered by zone
    qui reg `v' mach, vce(cluster zone_n)
    local b  = _b[mach]
    local se = _se[mach]
    local p  = 2 * ttail(e(df_r), abs(`b' / `se'))
    local st = cond(`p' < .01, "***", cond(`p' < .05, "**", cond(`p' < .1, "*", "")))
    if abs(`b') < 0.005 local b = 0
    local s = strtrim(string(`b', "%9.2f")) + "`st' (" + strtrim(string(`se', "%9.2f")) + ")"
    _cell t2 `r' 7 `"`s'"' ""
}
local ++r
_cell t2 `r' 1 `"N"' ""
forvalues k = 1/5 {
    qui count `k`k''
    local n = r(N)
    _cell t2 `r' `=`k'+1' `"`n'"' ""
}
_rule t2 `r'
qui count if demo_dob_known == 1
local ndob = r(N)
putdocx paragraph
_note `"Notes: Columns (1) to (5): sample means, standard deviations in parentheses; binary characteristics are shares between 0 and 1. Column (6): Machinga minus Karonga, from an OLS regression on a Machinga indicator; standard errors clustered by zone (31 zones) in parentheses; *** p<0.01, ** p<0.05, * p<0.1. As reported by the learner. Age is the reported age (date of birth known for only `ndob' learners). Official age is standard + 5 (school entry at age 6). Assets: electricity, TV, stove, iron, sofa, dairy. Don't know answers are treated as missing. Other home languages are mainly Nkhonde/Ngonde, Ndali and Nyakyusa in Karonga. "'

* ===============================================================
* TABLES 3 and 4: subtask results by standard and sex
* ===============================================================
local g3 ""
local g4 "if child_standard == 3"
local g5 "if child_standard == 4"
local g7 "if female == 1"
local g8 "if female == 0"

local tabno = 2
foreach domain in egra egma {
    local ++tabno
    local DOM = upper("`domain'")
    local tasks : char _dta[`domain'_subtasks]
    local ntask : word count `tasks'
    local extra = ("`domain'" == "egra")
    local nr = 1 + `ntask' + 1 + 1
    local h2 ""
    local h3 "if child_standard == 3"
    local h4 "if child_standard == 4"
    local h5 "if female == 1"
    local h6 "if female == 0"

    putdocx paragraph, style(Heading2)
    _ttl `"Table `tabno': `DOM' results by subtask (number of items correct)"'
    _newtab t`tabno' `nr' 6
    local c = 0
    foreach h in "Subtask" "All" "Standard 3" "Standard 4" "Girls" "Boys" {
        local ++c
        _cell t`tabno' 1 `c' `"`h'"' "bold"
    }

    local r = 1
    local missnote ""
    foreach s of local tasks {
        local ++r
        local v   : char pct_`s'[scorevar]
        local m   : char pct_`s'[max]
        local lab : char pct_`s'[lab]
        local d = cond(`m' <= 10, 2, 1)
        _cell t`tabno' `r' 1 `"`lab' (max `m')"' ""
        forvalues c = 2/6 {
            _msd `v' `h`c'', dec(`d')
            _cell t`tabno' `r' `c' `"`r(s)'"' ""
        }
        qui count if missing(`v')
        local nmiss = r(N)
        local w = cond(`nmiss' == 1, "learner", "learners")
        if `nmiss' > 0 local missnote "`missnote' `lab' is blank for `nmiss' `w'."
    }

    local ++r
    _cell t`tabno' `r' 1 `"`DOM' index (z)"' ""
    forvalues c = 2/6 {
        _msd z_`domain' `h`c'', dec(2)
        _cell t`tabno' `r' `c' `"`r(s)'"' ""
    }

    local ++r
    _cell t`tabno' `r' 1 `"N"' ""
    forvalues c = 2/6 {
        qui count `h`c''
        local nn = r(N)
        _cell t`tabno' `r' `c' `"`nn'"' ""
    }
    _rule t`tabno' `r'

    local note "Notes: Mean number of items correct, standard deviation in parentheses; the maximum score is shown after each subtask. `DOM' index: sum of the subtask z-scores, re-standardized within standard against the control group (control mean 0, SD 1)."
    if `extra' {
        local note "`note' The four timed subtasks (letter, syllable and familiar word reading, oral reading fluency) are reported as items correct only; per-minute rates are withheld until the timer setting is confirmed."
    }
    putdocx paragraph
    _note `"`note'`missnote' "'
}

* ===============================================================
* FIGURES 1 and 2: zero-score rates by subtask, by standard and by sex
* ===============================================================
foreach domain in egra egma {
    local `domain'_tasks : char _dta[`domain'_subtasks]
    foreach s of local `domain'_tasks {
        local flab_`s' : char pct_`s'[lab]
    }
}
local fignum = 0
foreach domain in egra egma {
    local ++fignum
    local tasks ``domain'_tasks'
    local DOM = upper("`domain'")
    preserve
        keep key child_standard female zero_*
        reshape long zero_, i(key) j(task) string
        replace zero_ = zero_ * 100
        gen sord = .
        cap label drop sord_lab
        local i = 0
        foreach s of local tasks {
            local ++i
            replace sord = `i' if task == "`s'"
            * figure label without the part in parentheses, so it is not cut off
            local fl = ustrregexra("`flab_`s''", " \(.*$", "")
            if "`s'" == "lcb" local fl "Listening: literal"
            if "`s'" == "lcc" local fl "Listening: inference"
            label define sord_lab `i' "`fl'", add
        }
        keep if !missing(sord)
        label values sord sord_lab

        graph hbar (mean) zero_, over(child_standard) over(sord, label(labsize(small))) ///
            asyvars ytitle("% of learners with zero score") ylabel(0(20)100) ///
            blabel(bar, format(%3.0f) size(vsmall)) legend(rows(1) size(small) position(6)) ///
            title("By standard", size(medium)) name(gA, replace) nodraw
        graph hbar (mean) zero_, over(female) over(sord, label(labsize(small))) ///
            asyvars ytitle("% of learners with zero score") ylabel(0(20)100) ///
            blabel(bar, format(%3.0f) size(vsmall)) legend(rows(1) size(small) position(6)) ///
            title("By sex", size(medium)) name(gB, replace) nodraw
        graph combine gA gB, cols(2) ycommon xsize(11) ysize(5) ///
            graphregion(color(white)) name(gC, replace)
        graph export "$out/fig`fignum'_`domain'_zero.png", replace width(2400)
        global TXFIG "fig`fignum'_`domain'_zero"
    restore

    putdocx paragraph, style(Heading2)
    _ttl `"Figure `fignum': `DOM' zero-score rates by subtask"'
    putdocx paragraph, halign(center)
    putdocx image "$out/fig`fignum'_`domain'_zero.png", width(6.5)
    putdocx paragraph
    _note `"Notes: Share of assessed learners who answered no item correctly in each subtask. "'
}

* ===============================================================
* TABLE 5: intra-cluster correlation and MDE allowing for zone effects
* ===============================================================
* MDE of the treatment effect under a three-level model (zone, school,
* learner), computed for the actual assignment of schools to arms and
* zones. Two estimators: GLS (random effects) and OLS with district
* fixed effects (its true sampling variance, i.e. what zone-clustered
* standard errors estimate). Schools in all-treatment and all-control
* zones share a zone effect, so these MDEs exceed the simple formula
* that treats schools as independent.
cap mata: mata drop _mde3()
mata:
real rowvector _mde3(real colvector zone, real colvector strata,
    real colvector t, real colvector m, real scalar sz, real scalar ss,
    real scalar se, real scalar R2, real scalar k1, real scalar k2)
{
    real matrix X, V, W, A, Z
    real scalar vols, vgls, S
    S = rows(t)
    X = t, designmatrix(strata)
    // same-zone indicator for every pair of schools (S x S)
    Z = (zone * J(1, S, 1)) :== (J(S, 1, 1) * zone')
    V = diag(ss :+ se :/ m) + sz * Z
    V = V * (1 - R2)
    W = diag(m)
    A = invsym(X' * W * X) * X' * W
    vols = (A * V * A')[1, 1]
    vgls = invsym(X' * invsym(V) * X)[1, 1]
    return((k1 * sqrt(vgls), k2 * sqrt(vgls), k1 * sqrt(vols), k2 * sqrt(vols)))
}
end

* baseline variance shares, net of district (the strata in the design)
foreach domain in egra egma {
    qui mixed z_`domain' i.strata || zone_n: || emis:, reml
    local vz = exp(2 * _b[lns1_1_1:_cons])
    local vs = exp(2 * _b[lns2_1_1:_cons])
    local ve = exp(2 * _b[lnsig_e:_cons])
    local tot = `vz' + `vs' + `ve'
    local iz_`domain' = `vz' / `tot'
    local is_`domain' = `vs' / `tot'
    di as text "`domain': zone ICC = " %5.3f `iz_`domain'' ", school ICC = " %5.3f `is_`domain''
}

* design parameters
local R2  = 0.45
local zs1 = invnormal(0.975) + invnormal(0.80)
local zs2 = invnormal(1 - 0.036 / 2) + invnormal(0.80)
local izd = 0.065
local isd = 0.147

* scenario 1: design (all 380 schools, 10 learners each)
preserve
    use "$clean/school_assignment.dta", clear
    gen _m = 10
    qui count
    local J1 = r(N)
    local m1 = 10
    mata: st_matrix("_r1", _mde3(st_data(., "zone_n"), st_data(., "strata"), st_data(., "treat"), st_data(., "_m"), `izd', `isd', 1 - `izd' - `isd', `R2', `zs1', `zs2'))
restore
* scenarios 2 to 4: achieved sample (assessed schools, actual learners per school)
preserve
    keep if _schtag
    gen _m = _nsch
    qui count
    local J2 = r(N)
    qui sum _m
    local m2 = r(mean)
    mata: st_matrix("_r2", _mde3(st_data(., "zone_n"), st_data(., "strata"), st_data(., "treat"), st_data(., "_m"), `izd', `isd', 1 - `izd' - `isd', `R2', `zs1', `zs2'))
    mata: st_matrix("_r3", _mde3(st_data(., "zone_n"), st_data(., "strata"), st_data(., "treat"), st_data(., "_m"), `iz_egra', `is_egra', 1 - `iz_egra' - `is_egra', `R2', `zs1', `zs2'))
    mata: st_matrix("_r4", _mde3(st_data(., "zone_n"), st_data(., "strata"), st_data(., "treat"), st_data(., "_m"), `iz_egma', `is_egma', 1 - `iz_egma' - `is_egma', `R2', `zs1', `zs2'))
restore

local lab1 "Design: 380 schools, 10 learners each, design ICCs"
local lab2 "Achieved sample, design ICCs"
local lab3 "Achieved sample, baseline ICCs of EGRA index"
local lab4 "Achieved sample, baseline ICCs of EGMA index"
local J3 = `J2'
local J4 = `J2'
local m3 = `m2'
local m4 = `m2'
local izv1 = `izd'
local isv1 = `isd'
local izv2 = `izd'
local isv2 = `isd'
local izv3 = `iz_egra'
local isv3 = `is_egra'
local izv4 = `iz_egma'
local isv4 = `is_egma'

putdocx paragraph, style(Heading2)
_ttl `"Table 5: Intra-cluster correlation and minimum detectable effect (MDE)"'
_newtab t5 5 9
local c = 0
foreach h in "Scenario" "Schools" "Learners per school" "Zone ICC" "School ICC" "GLS, one outcome" "GLS, two outcomes" "Zone-clustered OLS, one outcome" "Zone-clustered OLS, two outcomes" {
    local ++c
    _cell t5 1 `c' `"`h'"' "bold"
}
forvalues k = 1/4 {
    local r = `k' + 1
    local tJ  = strtrim(string(`J`k'', "%9.0f"))
    local tm  = strtrim(string(`m`k'', "%9.1f"))
    local tiz = strtrim(string(`izv`k'', "%9.3f"))
    local tis = strtrim(string(`isv`k'', "%9.3f"))
    _cell t5 `r' 1 `"`lab`k''"' ""
    _cell t5 `r' 2 `"`tJ'"' ""
    _cell t5 `r' 3 `"`tm'"' ""
    _cell t5 `r' 4 `"`tiz'"' ""
    _cell t5 `r' 5 `"`tis'"' ""
    forvalues q = 1/4 {
        local v = strtrim(string(_r`k'[1, `q'], "%9.3f"))
        _cell t5 `r' `=`q'+5' `"`v'"' ""
    }
    di as text %-55s "`lab`k''" "  GLS " %5.3f _r`k'[1,1] " / " %5.3f _r`k'[1,2] "   OLS " %5.3f _r`k'[1,3] " / " %5.3f _r`k'[1,4]
}
_rule t5 5
putdocx paragraph
_note `"Notes: MDE in standard deviations, power 0.80, two-sided alpha = 0.05 (one outcome) or 0.036 (two co-primary outcomes, McConnell and Vera-Hernandez correction). Variance from a three-level model (zone, school, learner) applied to the actual assignment of schools to arms and zones, with district fixed effects and ANCOVA R-squared = 0.45 as in the design (applied to all variance components). GLS: random-effects (generalized least squares) estimator. Zone-clustered OLS: OLS with district fixed effects, using its sampling variance under the three-level model, which is what standard errors clustered by zone estimate. Schools in all-treatment and all-control zones share a zone effect, so these MDEs are larger than the design-stage figures, which treat schools as independent (0.116 and 0.122 SD for the design). Baseline ICCs: variance shares from a mixed model of the index with district fixed effects and zone and school random effects (REML). Learners per school is the mean over schools; the calculation uses each school's actual number. "'

* ===============================================================
* helper for balance tables: difference with chosen controls / clusters
* ===============================================================
cap program drop _bal
program define _bal, rclass
    syntax varname [if], by(varname) [ctrl(string) clus(string) dec(integer 2)]
    if "`clus'" == "" local vce "vce(robust)"
    else local vce "vce(cluster `clus')"
    qui reg `varlist' `by' `ctrl' `if', `vce'
    local b  = _b[`by']
    local se = _se[`by']
    local p  = 2 * ttail(e(df_r), abs(`b' / `se'))
    local st = cond(`p' < .01, "***", cond(`p' < .05, "**", cond(`p' < .1, "*", "")))
    if abs(`b') < 0.5 * 10^(-`dec') local b = 0
    return local s = strtrim(string(`b', "%9.`dec'f")) + "`st' (" + strtrim(string(`se', "%9.`dec'f")) + ")"
end

* rows of the balance tables: variable:type (p = binary, shown in %)
local spanel sch_feeding:p sch_befit:p sch_dshift:p loc_mostrural:p loc_rural:p ///
    loc_semiurban:p tch_std3:m tch_std4:m sv_staff:m sv_fshare:p sv_tpresent:p _nsch:m
local lpanel female:p age:m overage2:p live_parents:p mother_rw:p meal_skip:p ///
    asset_count:m floor_finished:p z_egra:m z_egma:m zero_orf:p
* variables in the joint F tests (one location dummy left out)
local sjoint sch_feeding sch_befit sch_dshift loc_mostrural loc_semiurban tch_std3 tch_std4 sv_staff sv_fshare sv_tpresent _nsch
local ljoint female age live_parents mother_rw meal_skip asset_count floor_finished z_egra z_egma
local vlab_sch_feeding   "School feeding programme"
local vlab_sch_befit     "BeFIT programme"
local vlab_sch_dshift    "Double shift"
local vlab_loc_mostrural "Location: most rural"
local vlab_loc_rural     "Location: rural"
local vlab_loc_semiurban "Location: semi-urban"
local vlab_tch_std3      "Standard 3 teachers"
local vlab_tch_std4      "Standard 4 teachers"
local vlab__nsch         "Learners assessed per school"
local vlab_sv_staff      "Total staff"
local vlab_sv_head       "Deputy head teachers"
local vlab_sv_sechead    "Section heads"
local vlab_sv_teachers   "Teachers"
local vlab_sv_sne        "SNE teachers"
local vlab_sv_fshare     "Female staff share"
local vlab_sv_tpresent   "Teachers present on the day of the visit"
qui count if _schtag
local nsch_all = r(N)
qui count if _schtag & has_sv
local nsv = r(N)
local vlab_female        "Girl"
local vlab_age           "Age (years)"
local vlab_overage2      "2 or more years above official age"
local vlab_live_parents  "Lives with parents"
local vlab_mother_rw     "Mother can read and write (if known)"
local vlab_meal_skip     "Skipped a meal in the past week"
local vlab_asset_count   "Household assets owned (of 6)"
local vlab_floor_finished "Finished floor"
local vlab_z_egra        "EGRA index (z)"
local vlab_z_egma        "EGMA index (z)"
local vlab_zero_orf      "Zero score in oral reading fluency"
local ns : word count `spanel'
local nl : word count `lpanel'
gen double _y = .

* ===============================================================
* TABLE 6: coverage of the assignment list
* ===============================================================
preserve
    keep if _schtag
    keep emis _nsch
    tempfile asch
    save `asch'
    use "$clean/school_assignment.dta", clear
    merge 1:1 emis using `asch', keep(master match)
    gen byte sch_assessed = (_merge == 3)
    drop _merge
    replace _nsch = 0 if missing(_nsch)

    local q1 "arm4 == 1"
    local q2 "arm4 == 2"
    local q3 "arm4 == 3"
    local q4 "arm4 == 4"
    local q5 "treat == 1"
    local q6 "treat == 0"
    local q7 "1 == 1"
    local ql1 "Treatment, all-treatment zones"
    local ql2 "Treatment, mixed zones"
    local ql3 "Control, mixed zones"
    local ql4 "Control, all-control zones"
    local ql5 "All treatment"
    local ql6 "All control"
    local ql7 "Total"

    putdocx paragraph, style(Heading2)
    _ttl `"Table 6: Coverage of the assignment list"'
    _newtab t6 8 7
    local c = 0
    foreach h in "Group" "Zones" "Schools assigned" "Schools assessed" "Schools assessed (%)" "Learners assessed" "Learners per assessed school" {
        local ++c
        _cell t6 1 `c' `"`h'"' "bold"
    }
    forvalues k = 1/7 {
        local r = `k' + 1
        _cell t6 `r' 1 `"`ql`k''"' ""
        qui levelsof zone_n if `q`k'', local(zz)
        local nz : word count `zz'
        qui count if `q`k''
        local na = r(N)
        qui count if `q`k'' & sch_assessed
        local nsa = r(N)
        qui sum _nsch if `q`k''
        local nla = r(sum)
        local pc  = strtrim(string(100 * `nsa' / `na', "%9.1f"))
        local lps = strtrim(string(`nla' / `nsa', "%9.1f"))
        _cell t6 `r' 2 `"`nz'"' ""
        _cell t6 `r' 3 `"`na'"' ""
        _cell t6 `r' 4 `"`nsa'"' ""
        _cell t6 `r' 5 `"`pc'"' ""
        _cell t6 `r' 6 `"`nla'"' ""
        _cell t6 `r' 7 `"`lps'"' ""
    }
    putdocx table t6(6, .), border(top)
    putdocx table t6(8, .), border(top)
    _rule t6 8

    * treatment - control difference in coverage (schools)
    qui reg sch_assessed treat i.strata, vce(cluster zone_n)
    local cb  = strtrim(string(100 * _b[treat], "%9.1f"))
    local cse = strtrim(string(100 * _se[treat], "%9.1f"))
    local cp  = strtrim(string(2 * ttail(e(df_r), abs(_b[treat] / _se[treat])), "%9.3f"))
    qui count
    local nlist = r(N)
    qui levelsof zone_n, local(zz)
    local nzone : word count `zz'
restore
putdocx paragraph
_note `"Notes: Assignment list: `nlist' schools in `nzone' zones. A school counts as assessed if it has at least one assessed learner in the data. Mixed zones contain both treatment and control schools, so the zones of All treatment and All control overlap. Treatment minus control difference in the share of schools assessed: `cb' percentage points (SE `cse', p = `cp'), from an OLS regression on a treatment indicator with district (strata) fixed effects, standard errors clustered by zone. Reasons for the schools not assessed are to be confirmed by IPA. "'

* ===============================================================
* TABLE 7: balance, treatment vs control
* ===============================================================
local nr = 1 + (1 + `ns' + 2) + (1 + `nl' + 2)
putdocx paragraph, style(Heading2)
_ttl `"Table 7: Baseline balance, treatment vs control"'
_newtab t7 `nr' 4
local c = 0
foreach h in "Characteristic" "Control" "Treatment" "Difference" {
    local ++c
    _cell t7 1 `c' `"`h'"' "bold"
}
local r = 1
foreach panel in s l {
    local ++r
    if "`panel'" == "s" {
        _cell t7 `r' 1 `"Panel A: schools"' "bold italic"
        local smp "_schtag == 1"
    }
    else {
        _cell t7 `r' 1 `"Panel B: learners"' "bold italic"
        local smp "1 == 1"
    }
    foreach item of local `panel'panel {
        local ++r
        local v = substr("`item'", 1, strpos("`item'", ":") - 1)
        local t = substr("`item'", strpos("`item'", ":") + 1, .)
        qui replace _y = `v'
        local d = 2
        _cell t7 `r' 1 `"`vlab_`v''"' ""
        forvalues a = 0/1 {
            qui sum _y if `smp' & treat == `a'
            local mu = r(mean)
            if abs(`mu') < 0.5 * 10^(-`d') local mu = 0
            local s = strtrim(string(`mu', "%9.2f")) + " (" + strtrim(string(r(sd), "%9.2f")) + ")"
            _cell t7 `r' `=`a'+2' `"`s'"' ""
        }
        _bal _y if `smp', by(treat) ctrl(i.strata) clus(zone_n) dec(`d')
        _cell t7 `r' 4 `"`r(s)'"' ""
    }
    local ++r
    _cell t7 `r' 1 `"Observations"' ""
    forvalues a = 0/1 {
        qui count if `smp' & treat == `a'
        local n = r(N)
        _cell t7 `r' `=`a'+2' `"`n'"' ""
    }
    qui count if `smp' & !missing(treat)
    local n = r(N)
    _cell t7 `r' 4 `"`n'"' ""
    local ++r
    _cell t7 `r' 1 `"Joint F test, p-value"' ""
    qui reg treat ``panel'joint' i.strata if `smp', vce(cluster zone_n)
    local nj = e(N)
    if "`panel'" == "s" local njs = e(N)
    qui test ``panel'joint'
    local pj = strtrim(string(r(p), "%9.3f"))
    _cell t7 `r' 4 `"`pj'"' ""
    di as text "Table 7 panel `panel': joint F p = `pj' (N = `nj')"
}
_rule t7 `r'
putdocx paragraph
_note `"Notes: Means, standard deviations in parentheses; binary characteristics are shares. Column (3): treatment minus control, OLS with district fixed effects; standard errors clustered by zone (31 zones) in parentheses; *** p<0.01, ** p<0.05, * p<0.1. Panel A: assessed schools; total staff, female staff share and teachers present from the school survey (`nsv' schools), other rows from the assignment list. Joint F test: treatment indicator on all characteristics in the panel, district fixed effects (`njs' schools in Panel A). Indices standardized against the control group. "'

* ===============================================================
* TABLE 8: school staff and teacher attendance (school survey)
* ===============================================================
local svrows sv_staff sv_head sv_sechead sv_teachers sv_sne sv_fshare sv_tpresent
local nsr : word count `svrows'
local nr = 1 + `nsr' + 1
putdocx paragraph, style(Heading2)
_ttl `"Table 8: School staff and teacher attendance"'
_newtab t8 `nr' 4
local c = 0
foreach h in "Characteristic" "All" "Control" "Treatment" {
    local ++c
    _cell t8 1 `c' `"`h'"' "bold"
}
local r = 1
foreach v of local svrows {
    local ++r
    local d = cond(inlist("`v'", "sv_fshare", "sv_tpresent"), 2, 1)
    _cell t8 `r' 1 `"`vlab_`v''"' ""
    forvalues a = 0/2 {
        if `a' == 0 local g "1 == 1"
        else local g "treat == `=`a'-1'"
        qui sum `v' if _schtag & has_sv & `g'
        local s = strtrim(string(r(mean), "%9.`d'f")) + " (" + strtrim(string(r(sd), "%9.`d'f")) + ")"
        _cell t8 `r' `=`a'+2' `"`s'"' ""
    }
}
local ++r
_cell t8 `r' 1 `"Observations"' ""
forvalues a = 0/2 {
    if `a' == 0 local g "1 == 1"
    else local g "treat == `=`a'-1'"
    qui count if _schtag & has_sv & `g'
    local n = r(N)
    _cell t8 `r' `=`a'+2' `"`n'"' ""
}
_rule t8 `r'
putdocx paragraph
local svnote ""
if "`n_corr'" != "" & "`n_corr'" != "0" local svnote "`svnote' EMIS numbers for `n_corr' survey records were added from the IPA corrections file."
if "`n_noemis'" != "" & "`n_noemis'" != "0" local svnote "`svnote' `n_noemis' survey records without an EMIS number are not included."
if "`n_dup'" != "" & "`n_dup'" != "0" local svnote "`svnote' For `n_dup' schools with two submissions, the later one is used (to be confirmed by IPA)."
_note `"Notes: Assessed schools with a school survey (`nsv' of `nsch_all'). Means, standard deviations in parentheses. Staff counts as recorded in the school survey; total staff = deputy head teachers + section heads + teachers + SNE teachers (the head teacher is not counted). Teachers present: share of the teachers on the school teacher roster who were present on the day of the visit. Treatment-control differences for total staff, female staff share and teachers present are in the balance table.`svnote'"'

* ===============================================================
* TABLE 9: head teacher beliefs (school survey)
* share agreeing (4 or 5 on the 1-5 scale; 99 = don't know -> missing)
* ===============================================================
local hlist teachers_know_levels same_skills materials_by_level mixed_best ///
    instruction_specific group_by_age group_by_skills peers_similar smaller_groups
local hlab1 "1. Teachers know each learner's level"
local hlab2 "2. Same skills within a standard"
local hlab3 "3. Need materials for their level"
local hlab4 "4. Learn best in mixed-level classes"
local hlab5 "5. Need instruction at their level"
local hlab6 "6. Group by age, not skills"
local hlab7 "7. Group by skills, not age"
local hlab8 "8. Learn best with similar-skill peers"
local hlab9 "9. Smaller skill groups would help teachers"
local nh : word count `hlist'
local nr = 1 + `nh' + 2 + 1

* TaRL belief index (as agreed with the PIs): items 3 5 7 8 9 as coded,
* items 2 4 6 reverse-coded (6 - x), item 1 left out; mean of the items
* answered (don't know = missing); standardized to the control mean and SD.
* A second version leaves out item 4.
foreach h in materials_by_level instruction_specific group_by_skills peers_similar smaller_groups {
    gen _bi_`h' = sv_htb_`h'
}
foreach h in same_skills mixed_best group_by_age {
    gen _bi_`h' = 6 - sv_htb_`h'
}
egen _bi_all = rowmean(_bi_materials_by_level _bi_instruction_specific _bi_group_by_skills ///
    _bi_peers_similar _bi_smaller_groups _bi_same_skills _bi_mixed_best _bi_group_by_age)
egen _bi_no4 = rowmean(_bi_materials_by_level _bi_instruction_specific _bi_group_by_skills ///
    _bi_peers_similar _bi_smaller_groups _bi_same_skills _bi_group_by_age)
foreach v in all no4 {
    qui sum _bi_`v' if _schtag & has_sv & treat == 0
    gen z_belief_`v' = (_bi_`v' - r(mean)) / r(sd)
}
label var z_belief_all "TaRL belief index (z)"
label var z_belief_no4 "TaRL belief index without item 4 (z)"
qui alpha _bi_materials_by_level _bi_instruction_specific _bi_group_by_skills ///
    _bi_peers_similar _bi_smaller_groups _bi_same_skills _bi_mixed_best _bi_group_by_age ///
    if _schtag & has_sv, asis
local alpha_all = strtrim(string(r(alpha), "%4.2f"))
qui alpha _bi_materials_by_level _bi_instruction_specific _bi_group_by_skills ///
    _bi_peers_similar _bi_smaller_groups _bi_same_skills _bi_group_by_age ///
    if _schtag & has_sv, asis
local alpha_no4 = strtrim(string(r(alpha), "%4.2f"))
di as text "TaRL belief index: alpha = `alpha_all' (all 8 items), `alpha_no4' (without item 4)"

putdocx paragraph, style(Heading2)
_ttl `"Table 9: Head teacher beliefs"'
_newtab t9 `nr' 5
local c = 0
foreach h in "Statement" "All" "Control" "Treatment" "Difference" {
    local ++c
    _cell t9 1 `c' `"`h'"' "bold"
}
local r = 1
local k = 0
foreach h of local hlist {
    local ++r
    local ++k
    cap drop _ag
    gen byte _ag = sv_ag_htb_`h'
    _cell t9 `r' 1 `"`hlab`k''"' ""
    forvalues a = 0/2 {
        if `a' == 0 local g "1 == 1"
        else local g "treat == `=`a'-1'"
        qui sum _ag if _schtag & has_sv & `g'
        local v = strtrim(string(r(mean), "%9.2f")) + " (" + strtrim(string(r(sd), "%9.2f")) + ")"
        _cell t9 `r' `=`a'+2' `"`v'"' ""
    }
    _bal _ag if _schtag & has_sv, by(treat) ctrl(i.strata) clus(zone_n) dec(2)
    _cell t9 `r' 5 `"`r(s)'"' ""
}
drop _ag
local ilab_all "TaRL belief index (z)"
local ilab_no4 "TaRL belief index without item 4 (z)"
foreach v in all no4 {
    local ++r
    _cell t9 `r' 1 `"`ilab_`v''"' ""
    forvalues a = 0/2 {
        if `a' == 0 local g "1 == 1"
        else local g "treat == `=`a'-1'"
        qui sum z_belief_`v' if _schtag & has_sv & `g'
        local mu = r(mean)
        if abs(`mu') < 0.005 local mu = 0
        local v2 = strtrim(string(`mu', "%9.2f")) + " (" + strtrim(string(r(sd), "%9.2f")) + ")"
        _cell t9 `r' `=`a'+2' `"`v2'"' ""
    }
    _bal z_belief_`v' if _schtag & has_sv, by(treat) ctrl(i.strata) clus(zone_n) dec(2)
    _cell t9 `r' 5 `"`r(s)'"' ""
}
drop _bi_*
local ++r
_cell t9 `r' 1 `"Observations"' ""
forvalues a = 0/2 {
    if `a' == 0 local g "1 == 1"
    else local g "treat == `=`a'-1'"
    qui count if _schtag & has_sv & `g'
    local n = r(N)
    _cell t9 `r' `=`a'+2' `"`n'"' ""
}
_rule t9 `r'
putdocx paragraph
_note `"Notes: Columns (1) to (3): share of respondents who agree or strongly agree (4 or 5 on a five-point scale) with each statement, standard deviations in parentheses; all other answers, including don't know, are coded 0. Assessed schools with a school survey (`nsv'); the respondent was usually the head teacher or the deputy head teacher. Column (4): treatment minus control, OLS with district fixed effects; standard errors clustered by zone (31 zones) in parentheses; *** p<0.01, ** p<0.05, * p<0.1. TaRL belief index: mean of items 3, 5, 7, 8 and 9 and of items 2, 4 and 6 reverse-coded (1 to 5, higher = more aligned with TaRL), don't know treated as missing, standardized to the control group (mean 0, SD 1); item 1 is not included. Cronbach's alpha: `alpha_all' (`alpha_no4' without item 4). Statements are shortened; the full wording is in the appendix. "'

* ===============================================================
* APPENDIX TABLES A1 and A2: balance by stage of the randomization
*   A1: stage 1, zones assigned to all-treatment / all-control / mixed
*   A2: stage 2, schools assigned to treatment or control within mixed zones
* ===============================================================
cap program drop _bal2
program define _bal2, rclass
    * two differences from one regression (e.g. two zone-type indicators)
    syntax varname [if], v1(varname) v2(varname) [ctrl(string) clus(string) dec(integer 2)]
    if "`clus'" == "" local vce "vce(robust)"
    else local vce "vce(cluster `clus')"
    qui reg `varlist' `v1' `v2' `ctrl' `if', `vce'
    foreach k in 1 2 {
        local b  = _b[`v`k'']
        local se = _se[`v`k'']
        local p  = 2 * ttail(e(df_r), abs(`b' / `se'))
        local st = cond(`p' < .01, "***", cond(`p' < .05, "**", cond(`p' < .1, "*", "")))
        if abs(`b') < 0.5 * 10^(-`dec') local b = 0
        return local s`k' = strtrim(string(`b', "%9.`dec'f")) + "`st' (" + strtrim(string(`se', "%9.`dec'f")) + ")"
    }
end

gen byte ztype = 1 if rl_zone_type == "All C"
replace ztype = 2 if rl_zone_type == "All T"
replace ztype = 3 if rl_zone_type == "Mixed"
gen byte zt_allt = (ztype == 2) if !missing(ztype)
gen byte zt_mix  = (ztype == 3) if !missing(ztype)

* ---------------- Table A1: zone types ----------------
local nr = 1 + (1 + `ns' + 1) + (1 + `nl' + 1)
putdocx paragraph, style(Heading2)
_ttl `"Table A1: Baseline balance across zone types"'
_newtab tA1 `nr' 6
local c = 0
foreach h in "Characteristic" "All-control" "All-treatment" "Mixed" "(2) - (1)" "(3) - (1)" {
    local ++c
    _cell tA1 1 `c' `"`h'"' "bold"
}
local r = 1
foreach panel in s l {
    local ++r
    if "`panel'" == "s" {
        _cell tA1 `r' 1 `"Panel A: schools"' "bold italic"
        local smp "_schtag == 1"
    }
    else {
        _cell tA1 `r' 1 `"Panel B: learners"' "bold italic"
        local smp "1 == 1"
    }
    foreach item of local `panel'panel {
        local ++r
        local v = substr("`item'", 1, strpos("`item'", ":") - 1)
        qui replace _y = `v'
        _cell tA1 `r' 1 `"`vlab_`v''"' ""
        forvalues g = 1/3 {
            qui sum _y if `smp' & ztype == `g'
            local mu = r(mean)
            if abs(`mu') < 0.005 local mu = 0
            local s = strtrim(string(`mu', "%9.2f")) + " (" + strtrim(string(r(sd), "%9.2f")) + ")"
            _cell tA1 `r' `=`g'+1' `"`s'"' ""
        }
        _bal2 _y if `smp', v1(zt_allt) v2(zt_mix) ctrl(i.strata) clus(zone_n) dec(2)
        local d1 `"`r(s1)'"'
        local d2 `"`r(s2)'"'
        _cell tA1 `r' 5 `"`d1'"' ""
        _cell tA1 `r' 6 `"`d2'"' ""
    }
    local ++r
    _cell tA1 `r' 1 `"Observations"' ""
    forvalues g = 1/3 {
        qui count if `smp' & ztype == `g'
        local n = r(N)
        _cell tA1 `r' `=`g'+1' `"`n'"' ""
    }
}
_rule tA1 `r'
putdocx paragraph
_note `"Notes: First stage of the randomization: within each district, zones were assigned at random to all-treatment, all-control or mixed. Columns (1) to (3): sample means by zone type, standard deviations in parentheses; binary characteristics are shares between 0 and 1. Columns (4) and (5): differences relative to all-control zones, from one OLS regression on indicators for all-treatment and mixed zones with district (strata) fixed effects; standard errors clustered by zone (31 zones) in parentheses; *** p<0.01, ** p<0.05, * p<0.1. Panel A: one observation per assessed school; total staff, female staff share and teachers present from the school survey (`nsv' of `nsch_all' schools), other characteristics from the assignment list. Panel B: assessed learners. "'

* ---------------- Table A4: four assignment groups ----------------
* columns: all-control, all-treatment, mixed-zone treatment, mixed-zone
* control; last column: p-value of the joint test that the three group
* indicators are zero (all-control omitted), district FE, SE by zone
gen byte g_allt = (arm4 == 1) if !missing(arm4)
gen byte g_mixt = (arm4 == 2) if !missing(arm4)
gen byte g_mixc = (arm4 == 3) if !missing(arm4)
local gord 4 1 2 3
local nr = 1 + (1 + `ns' + 1) + (1 + `nl' + 1)
putdocx paragraph, style(Heading2)
_ttl `"Table A4: Baseline balance across the four assignment groups"'
_newtab tA4 `nr' 6
local c = 0
foreach h in "Characteristic" "All-control" "All-treatment" "Mixed T" "Mixed C" "p-value" {
    local ++c
    _cell tA4 1 `c' `"`h'"' "bold"
}
local r = 1
foreach panel in s l {
    local ++r
    if "`panel'" == "s" {
        _cell tA4 `r' 1 `"Panel A: schools"' "bold italic"
        local smp "_schtag == 1"
    }
    else {
        _cell tA4 `r' 1 `"Panel B: learners"' "bold italic"
        local smp "1 == 1"
    }
    foreach item of local `panel'panel {
        local ++r
        local v = substr("`item'", 1, strpos("`item'", ":") - 1)
        qui replace _y = `v'
        _cell tA4 `r' 1 `"`vlab_`v''"' ""
        local c = 1
        foreach g of local gord {
            local ++c
            qui sum _y if `smp' & arm4 == `g'
            local mu = r(mean)
            if abs(`mu') < 0.005 local mu = 0
            local s = strtrim(string(`mu', "%9.2f")) + " (" + strtrim(string(r(sd), "%9.2f")) + ")"
            _cell tA4 `r' `c' `"`s'"' ""
        }
        qui reg _y g_allt g_mixt g_mixc i.strata if `smp', vce(cluster zone_n)
        qui test g_allt g_mixt g_mixc
        local pj = strtrim(string(r(p), "%9.3f"))
        _cell tA4 `r' 6 `"`pj'"' ""
    }
    local ++r
    _cell tA4 `r' 1 `"Observations"' ""
    local c = 1
    foreach g of local gord {
        local ++c
        qui count if `smp' & arm4 == `g'
        local n = r(N)
        _cell tA4 `r' `c' `"`n'"' ""
    }
}
_rule tA4 `r'
putdocx paragraph
_note `"Notes: Columns (1) to (4): means by assignment group (Mixed T and Mixed C: treatment and control schools in mixed zones), standard deviations in parentheses; binary characteristics are shares. Column (5): p-value of the joint test that the indicators for groups (2) to (4) are zero (all-control omitted), from an OLS regression with district fixed effects; standard errors clustered by zone (31 zones). Panel A: assessed schools; total staff, female staff share and teachers present from the school survey (`nsv' schools), other rows from the assignment list. Panel B: assessed learners. "'

* ---------------- Table A2: within mixed zones ----------------
local nr = 1 + (1 + `ns' + 2) + (1 + `nl' + 2)
putdocx paragraph, style(Heading2)
_ttl `"Table A2: Baseline balance within mixed zones"'
_newtab tA2 `nr' 4
local c = 0
foreach h in "Characteristic" "Control" "Treatment" "Difference" {
    local ++c
    _cell tA2 1 `c' `"`h'"' "bold"
}
local r = 1
foreach panel in s l {
    local ++r
    if "`panel'" == "s" {
        _cell tA2 `r' 1 `"Panel A: schools"' "bold italic"
        local smp "_schtag == 1 & mixedz == 1"
        local c1 ""
        local jvce "vce(robust)"
    }
    else {
        _cell tA2 `r' 1 `"Panel B: learners"' "bold italic"
        local smp "mixedz == 1"
        local c1 "emis"
        local jvce "vce(cluster emis)"
    }
    foreach item of local `panel'panel {
        local ++r
        local v = substr("`item'", 1, strpos("`item'", ":") - 1)
        qui replace _y = `v'
        _cell tA2 `r' 1 `"`vlab_`v''"' ""
        forvalues a = 0/1 {
            qui sum _y if `smp' & treat == `a'
            local mu = r(mean)
            if abs(`mu') < 0.005 local mu = 0
            local s = strtrim(string(`mu', "%9.2f")) + " (" + strtrim(string(r(sd), "%9.2f")) + ")"
            _cell tA2 `r' `=`a'+2' `"`s'"' ""
        }
        _bal _y if `smp', by(treat) ctrl(i.zone_n) clus(`c1') dec(2)
        _cell tA2 `r' 4 `"`r(s)'"' ""
    }
    local ++r
    _cell tA2 `r' 1 `"Observations"' ""
    forvalues a = 0/1 {
        qui count if `smp' & treat == `a'
        local n = r(N)
        _cell tA2 `r' `=`a'+2' `"`n'"' ""
    }
    qui count if `smp' & !missing(treat)
    local n = r(N)
    _cell tA2 `r' 4 `"`n'"' ""
    local ++r
    _cell tA2 `r' 1 `"Joint F test, p-value"' ""
    qui reg treat ``panel'joint' i.zone_n if `smp', `jvce'
    qui test ``panel'joint'
    local pj = strtrim(string(r(p), "%9.3f"))
    _cell tA2 `r' 4 `"`pj'"' ""
    di as text "Table A2 panel `panel': joint F p = `pj'"
}
_rule tA2 `r'
putdocx paragraph
_note `"Notes: Schools in mixed zones only, assigned to treatment or control within zone. Means, standard deviations in parentheses; binary characteristics are shares. Column (3): treatment minus control, OLS with zone fixed effects; robust standard errors (Panel A) or clustered by school (Panel B) in parentheses; *** p<0.01, ** p<0.05, * p<0.1. Joint F test: treatment indicator on all characteristics in the panel, zone fixed effects. Total staff, female staff share and teachers present from the school survey; other school rows from the assignment list. "'

* ===============================================================
* APPENDIX TABLE A3: do treatment-comparison gaps grow with the
* assessment date? (possible early exposure to the programme)
* ===============================================================
cap program drop _coef
program define _coef, rclass
    * "coef*** (se)" for one coefficient of the last regression
    args name dec
    local b  = _b[`name']
    local se = _se[`name']
    local p  = 2 * ttail(e(df_r), abs(`b' / `se'))
    local st = cond(`p' < .01, "***", cond(`p' < .05, "**", cond(`p' < .1, "*", "")))
    if abs(`b') < 0.5 * 10^(-`dec') local b = 0
    return local s = strtrim(string(`b', "%9.`dec'f")) + "`st' (" + strtrim(string(`se', "%9.`dec'f")) + ")"
end

* weeks since the first assessment day (from the tablet start time)
gen _day = dofc(start_tc)
qui sum _day
local day0 = r(min)
local day1 = r(max)
gen double _wk  = (_day - `day0') / 7
gen double _txw = treat * _wk
label var _wk  "Weeks since start of fieldwork"
label var _txw "Treatment x weeks"

* timing check: within mixed zones, were treatment and comparison
* schools visited at about the same time? (school level, zone FE)
* school visit time = mean over the school's assessed learners, so the
* result does not depend on which learner row is tagged
bysort emis: egen double _wks = mean(_wk)
qui reg _wks treat i.zone_n if _schtag & mixedz == 1, vce(robust)
local tw  = strtrim(string(_b[treat], "%9.2f"))
local twse = strtrim(string(_se[treat], "%9.2f"))
qui sum _wks if _schtag & mixedz == 1 & treat == 0
local wc = strtrim(string(r(mean), "%9.1f"))
qui sum _wks if _schtag & mixedz == 1 & treat == 1
local wt = strtrim(string(r(mean), "%9.1f"))

* week of fieldwork (1 = first 7 days) for the week fixed-effects version
gen byte wk_n = floor(_wk) + 1
qui sum wk_n
local nwk = r(max)
di as text "Schools in mixed zones by week of fieldwork and arm:"
tab wk_n treat if _schtag & mixedz == 1

putdocx paragraph, style(Heading2)
_ttl `"Table A3: Treatment-comparison differences by assessment date"'
_newtab tA3 8 9
local c = 0
foreach h in "Variable" "EGRA" "EGMA" "EGRA" "EGMA" "EGRA" "EGMA" "EGRA" "EGMA" {
    local ++c
    _cell tA3 1 `c' `"`h'"' "bold"
}
_cell tA3 2 1 `"Treatment"' ""
_cell tA3 3 1 `"Weeks since start"' ""
_cell tA3 4 1 `"Treatment x weeks"' ""
_cell tA3 5 1 `"Week fixed effects"' ""
_cell tA3 6 1 `"Interactions, joint p"' ""
_cell tA3 7 1 `"Sample"' ""
_cell tA3 8 1 `"Observations"' ""
* mixed zones: zone FE, SEs by school; all zones: district FE, SEs by zone
* linear: treatment, weeks since start and their interaction
* week FE: treatment, week fixed effects and their interactions with
* treatment (treatment coefficient = gap in week 1); joint test that all
* interactions are zero
di as text "All schools by week of fieldwork and arm:"
tab wk_n treat if _schtag
local col = 1
foreach smp in mixed all {
    if "`smp'" == "mixed" {
        local cond "if mixedz == 1"
        local fe "i.zone_n"
        local vce "vce(cluster emis)"
        local slab "Mixed"
    }
    else {
        local cond ""
        local fe "i.strata"
        local vce "vce(cluster zone_n)"
        local slab "All"
    }
    foreach spec in linear weekfe {
        foreach y in egra egma {
            local ++col
            if "`spec'" == "linear" {
                qui reg z_`y' treat _wk _txw `fe' `cond', `vce'
                local k = 1
                foreach nm in treat _wk _txw {
                    local ++k
                    _coef `nm' 3
                    local v `"`r(s)'"'
                    _cell tA3 `k' `col' `"`v'"' ""
                }
                _cell tA3 5 `col' `"No"' ""
                di as text "Table A3 `y' (linear, `smp'): treat x weeks = " %6.3f _b[_txw] " (" %5.3f _se[_txw] ")"
            }
            else {
                qui reg z_`y' i.treat##i.wk_n `fe' `cond', `vce'
                _coef 1.treat 3
                local v `"`r(s)'"'
                _cell tA3 2 `col' `"`v'"' ""
                qui testparm i.treat#i.wk_n
                local pj = strtrim(string(r(p), "%9.3f"))
                local dfj = r(df)
                _cell tA3 5 `col' `"Yes"' ""
                _cell tA3 6 `col' `"`pj'"' ""
                di as text "Table A3 `y' (week FE, `smp'): joint p = `pj' (`dfj' interactions)"
            }
            _cell tA3 7 `col' `"`slab'"' ""
            local n = e(N)
            _cell tA3 8 `col' `"`n'"' ""
        }
    }
}
_rule tA3 8
local d0 = string(`day0', "%tddd_Month_CCYY")
local d1 = string(`day1', "%tddd_Month_CCYY")
putdocx paragraph
_note `"Notes: OLS regressions of the learning index; *** p<0.01, ** p<0.05, * p<0.1. Columns (1) to (4): learners in mixed zones, zone fixed effects, standard errors clustered by school in parentheses. Columns (5) to (8): all learners, district fixed effects, standard errors clustered by zone in parentheses. Columns (1), (2), (5) and (6): treatment, weeks since the first assessment day (`d0'; last assessment `d1') and their interaction; a positive interaction would mean that treatment learners assessed later scored relatively higher, as expected if they had already been exposed to the programme. Columns (3), (4), (7) and (8): treatment, fixed effects for each week of fieldwork (`nwk' weeks) and their interactions with treatment; the treatment coefficient is the gap in week 1, and the joint p-value tests that all treatment x week interactions are zero. Within mixed zones, comparison schools were assessed on average `wc' weeks and treatment schools `wt' weeks after the start of fieldwork (difference with zone fixed effects: `tw' weeks, SE `twse'). "'

* ===============================================================
* APPENDIX TABLE A5: learning outcomes by district
* Machinga minus Karonga, controlling for standard, SEs clustered by zone
* ===============================================================
local etasks : char _dta[egra_subtasks]
local mtasks : char _dta[egma_subtasks]
local ne : word count `etasks'
local nm : word count `mtasks'
local nr = 1 + (1 + `ne' + 2) + (1 + `nm' + 1) + 1
putdocx paragraph, style(Heading2)
_ttl `"Table A5: Learning outcomes by district"'
_newtab tA5 `nr' 4
local c = 0
foreach h in "Subtask" "Karonga" "Machinga" "Difference" {
    local ++c
    _cell tA5 1 `c' `"`h'"' "bold"
}
local r = 1
foreach domain in egra egma {
    local ++r
    if "`domain'" == "egra" _cell tA5 `r' 1 `"Panel A: EGRA and listening comprehension (items correct)"' "bold italic"
    else _cell tA5 `r' 1 `"Panel B: EGMA (items correct)"' "bold italic"
    local tasks = cond("`domain'" == "egra", "`etasks'", "`mtasks'")
    foreach s of local tasks {
        local ++r
        local v   : char pct_`s'[scorevar]
        local m   : char pct_`s'[max]
        local lab : char pct_`s'[lab]
        local d = cond(`m' <= 10, 2, 1)
        _cell tA5 `r' 1 `"`lab' (max `m')"' ""
        _msd `v' if mach == 0, dec(`d')
        _cell tA5 `r' 2 `"`r(s)'"' ""
        _msd `v' if mach == 1, dec(`d')
        _cell tA5 `r' 3 `"`r(s)'"' ""
        _bal `v', by(mach) ctrl(i.child_standard) clus(zone_n) dec(`d')
        _cell tA5 `r' 4 `"`r(s)'"' ""
    }
    if "`domain'" == "egra" local ilist "z_egra z_read"
    else local ilist "z_egma"
    foreach iv of local ilist {
        local ++r
        if "`iv'" == "z_egra" local ilab "EGRA index (z)"
        if "`iv'" == "z_read" local ilab "EGRA index without listening (z)"
        if "`iv'" == "z_egma" local ilab "EGMA index (z)"
        _cell tA5 `r' 1 `"`ilab'"' ""
        _msd `iv' if mach == 0, dec(2)
        _cell tA5 `r' 2 `"`r(s)'"' ""
        _msd `iv' if mach == 1, dec(2)
        _cell tA5 `r' 3 `"`r(s)'"' ""
        _bal `iv', by(mach) ctrl(i.child_standard) clus(zone_n) dec(2)
        _cell tA5 `r' 4 `"`r(s)'"' ""
        di as text "Table A5 `iv': Machinga - Karonga = `r(s)'"
    }
}
local ++r
_cell tA5 `r' 1 `"Learners (N)"' ""
forvalues k = 0/1 {
    qui count if mach == `k'
    local n = r(N)
    _cell tA5 `r' `=`k'+2' `"`n'"' ""
}
_rule tA5 `r'
putdocx paragraph
_note `"Notes: Assessed learners. Columns (1) and (2): means, standard deviations in parentheses. Column (3): Machinga minus Karonga, from an OLS regression on a Machinga indicator controlling for standard; standard errors clustered by zone (31 zones) in parentheses; *** p<0.01, ** p<0.05, * p<0.1. Indices are standardized within standard against the control group of both districts pooled. EGRA index without listening: sum of the z-scores of the six reading subtasks, standardized in the same way. Test items were in Chichewa (Section 4.1). "'

putdocx save "$out/baseline_learner_tables.docx", replace
log close
