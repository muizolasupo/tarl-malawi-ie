* Malawi TaRL RCT: master do-file
* Sets paths and runs each step in order.
* Run from the repository folder: do code/00_master.do

clear all
set more off
version 18

* Repository folder (current folder by default)
global root "`c(pwd)'"

* Paths
global code  "$root/code"
global raw   "$root/data/raw/05_10_26_Child Assessment Baseline Survey_DE_IDD.csv"
global admin "$root/data/admin"
global clean "$root/data/clean"
global out   "$root/output"
global logs  "$root/output/logs"

* Check the raw data are in place
cap confirm file "$raw"
if _rc {
    di as error "Raw data not found: $raw"
    di as error "See data/README.md."
    exit 601
}

cap mkdir "$clean"
cap mkdir "$logs"

* Baseline
do "$code/baseline/01_clean.do"
do "$code/baseline/02_construct.do"
do "$code/baseline/03_tables.do"
