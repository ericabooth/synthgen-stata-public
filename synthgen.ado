*! synthgen - generate a rank-preserving synthetic stand-in dataset
*! v1.0.7 27dec2026 Eric A. Booth, Sr Researcher, Texas 2036 <eric.a.booth@gmail.com>
*!                  Elizabeth Teas, Sr Research Scientist, Far Harbor, LLC <easohns@gmail.com>
*!
*! Gaussian-copula engine with empirical margins: every synthetic value is
*! an observed value, drawn with the source's frequencies, and the rank
*! (Spearman) correlations between variables are approximated through a
*! joint normal draw.  Refuses ID-shaped and string variables, with no
*! override.
*! Returns a utility-and-safety receipt: worst standardized mean gap,
*! worst rank-correlation gap, and the count of synthetic rows that
*! duplicate a real record.
*
* 1.0.7  27dec2026  a quoted saving() filename may contain a comma
* 1.0.6  27dec2026  r(maxdrho) is missing when no rank correlation can be computed;
*                   saving() is written before frame() is replaced
* 1.0.5  27dec2026  constant variables and extended missing values are accepted;
*                   labels are copied character by character
* 1.0.4  25dec2026  the data label says that a row can match a real record
* 1.0.3  11dec2026  documentation update
* 1.0.2  09nov2026  value labels copied without extra files; frame() must name
*                   another frame; n() must be positive
* 1.0.1  09nov2026  saving() accepts paths with spaces and replace, and is checked
*                   before any rows are drawn
* 1.0.0  30jul2026  first release

program define synthgen, rclass
    version 16
    syntax [varlist(numeric default=none)] [if] [in], ///
        [ SAVing(string asis) FRame(name) N(integer 0) SEed(integer 0) ///
          noREPort ]

    * ----- what to synthesize --------------------------------------------
    if "`varlist'" == "" {
        quietly ds, has(type numeric)
        local varlist `r(varlist)'
    }
    if "`varlist'" == "" {
        di as err "synthgen: no numeric variables to synthesize."
        exit 102
    }
    if `"`saving'"' == "" & "`frame'" == "" {
        di as err "synthgen: state where the synthetic rows land:" ///
            " saving(filename) and/or frame(name)."
        exit 198
    }
    if `n' < 0 {
        di as err "synthgen: n() must be a positive number of rows (or omitted for the source size)."
        exit 198
    }
    if "`frame'" != "" & "`frame'" == "`c(frame)'" {
        di as err "synthgen: frame(`frame') names the current frame, which holds the source data;" ///
            " choose another frame name."
        exit 110
    }

    * ----- saving(filename [, replace]) ----------------------------------
    * Split the filename from its suboptions and keep it quoted, so a path
    * with spaces works.  Checked here, before any work, so a bad saving() fails fast.
    local sfile ""
    local sreplace ""
    if `"`macval(saving)'"' != "" {
        gettoken sfile sopts : saving, parse(",") qed(squoted)
        if !`squoted' local sfile = strtrim(`"`macval(sfile)'"')
        local sopts = strtrim(`"`macval(sopts)'"')
        if substr(`"`macval(sopts)'"', 1, 1) == "," {
            local sopts = strtrim(substr(`"`macval(sopts)'"', 2, .))
        }
        if `"`macval(sfile)'"' == "" | `"`macval(sfile)'"' == "," {
            di as err "synthgen: saving() needs a filename."
            exit 198
        }
        if !inlist(`"`macval(sopts)'"', "", "replace") {
            di as err `"synthgen: saving() allows only the replace suboption, not `macval(sopts)'."'
            exit 198
        }
        local sreplace `sopts'
        * expand a leading ~ from HOME (USERPROFILE on Windows)
        if substr(`"`macval(sfile)'"', 1, 1) == "~" & ///
            inlist(substr(`"`macval(sfile)'"', 2, 1), "/", "\", "") {
            local hm : environment HOME
            if `"`macval(hm)'"' == "" local hm : environment USERPROFILE
            if `"`macval(hm)'"' == "" {
                di as err "synthgen: cannot expand ~ in saving(): HOME is not set."
                exit 601
            }
            local sfile = `"`macval(hm)'"' + substr(`"`macval(sfile)'"', 2, .)
        }
        * .dta when the file name has no extension, as -save- does
        local sbase = substr(`"`macval(sfile)'"', ///
            max(strrpos(`"`macval(sfile)'"', "/"), strrpos(`"`macval(sfile)'"', "\")) + 1, .)
        if strpos(`"`macval(sbase)'"', ".") == 0 {
            local sfile `"`macval(sfile)'.dta"'
        }
        if "`sreplace'" == "" {
            capture confirm file `"`macval(sfile)'"'
            if !_rc {
                di as err `"synthgen: file `macval(sfile)' already exists;"' ///
                    " use saving(filename, replace)."
                exit 602
            }
        }
    }

    marksample touse, novarlist
    quietly count if `touse'
    local srcN = r(N)
    if `srcN' < 10 {
        di as err "synthgen: only `srcN' usable observations; need at least 10."
        exit 2001
    }
    if `n' <= 0 local n = `srcN'
    if `seed' > 0 set seed `seed'
    local K : word count `varlist'

    * ----- ID-shaped refusal ---------------------------------------------
    * A variable whose nonmissing values are all distinct is an identifier
    * in numeric clothing; synthesizing it manufactures fake people with
    * real-looking keys.  Refuse loudly, no override.
    foreach v of local varlist {
        quietly {
            tempvar tag
            egen `tag' = tag(`v') if `touse' & !missing(`v')
            count if `tag' == 1
            local ndist = r(N)
            count if `touse' & !missing(`v')
            local nnm = r(N)
            drop `tag'
        }
        if `ndist' == `nnm' & `nnm' > 10 {
            di as err "synthgen: {bf:`v'} looks like an identifier" ///
                " (all `nnm' nonmissing values are distinct)." ///
                _n "  Drop it from the varlist; synthetic IDs are a" ///
                " re-identification hazard, not a feature.  No override."
            exit 459
        }
    }

    * ----- complete-case check for the correlation structure -------------
    tempvar cc
    quietly egen `cc' = rownonmiss(`varlist') if `touse'
    quietly count if `cc' == `K'
    local ccN = r(N)
    if `ccN' < 10 & `K' > 1 {
        di as err "synthgen: only `ccN' complete cases across the" ///
            " `K' variables; too few to estimate their correlation."
        exit 2001
    }

    * ----- engine (Mata): copula draw + empirical-quantile mapping -------
    tempname RES MISSRATE
    mata: _synthgen_engine("`varlist'", "`touse'", "`cc'", `K', `n', "`RES'", "`MISSRATE'")

    * ----- land the rows --------------------------------------------------
    tempname landing
    frame create `landing'
    frame `landing' {
        quietly set obs `n'
        local j = 0
        foreach v of local varlist {
            local ++j
            quietly gen double `v' = .
        }
        mata: st_store(., tokens("`varlist'"), st_matrix("`RES'"))
        * re-impose each source variable's missing share, independently
        local j = 0
        foreach v of local varlist {
            local ++j
            local mr = `MISSRATE'[1, `j']
            if `mr' > 0 {
                quietly replace `v' = . if runiform() < `mr'
            }
        }
        quietly compress
    }

    * carry labels across so the stand-in reads like the source
    mata: _synthgen_labels(tokens("`varlist'"), "`landing'")
    frame `landing': label data "SYNTHETIC stand-in (synthgen); a row can match a real record"

    * ----- utility-and-safety receipt ------------------------------------
    tempname D
    mata: _synthgen_receipt("`varlist'", "`touse'", "`landing'", `K', "`D'")
    local maxdmean = `D'[1,1]
    local maxdrho  = `D'[1,2]

    * exact-duplicate check: does any synthetic row equal a real row?
    tempvar lnk
    tempname realf
    local dupes 0
    frame put `varlist' if `touse', into(`realf')
    frame `realf' {
        foreach v of local varlist {
            quietly replace `v' = . if missing(`v')
        }
        quietly duplicates drop
    }
    frame `landing' {
        quietly frlink m:1 `varlist', frame(`realf') generate(`lnk')
        quietly count if !missing(`lnk')
        local dupes = r(N)
        quietly drop `lnk'
    }
    frame drop `realf'

    if "`report'" != "noreport" {
        di as txt _n "synthgen: `n' synthetic rows from `srcN' source rows," ///
            " `K' variables (complete cases for structure: `ccN')"
        di as txt "  worst standardized mean gap:      " as res %6.3f `maxdmean'
        di as txt "  worst rank-correlation gap:       " as res %6.3f `maxdrho'
        di as txt "  synthetic rows duplicating a real record: " as res `dupes'
        if `dupes' > 0 {
            di as txt "  (a duplicate is not automatically a leak on coarse" ///
                " variables, but it is the first thing to check)"
        }
    }

    * ----- write the products --------------------------------------------
    if `"`sfile'"' != "" {
        if "`sreplace'" != "" {
            frame `landing': save `"`macval(sfile)'"', replace
        }
        else frame `landing': save `"`macval(sfile)'"'
    }
    if "`frame'" != "" {
        capture frame drop `frame'
        frame copy `landing' `frame'
        di as txt `"  synthetic rows in frame {bf:`frame'}"'
    }
    frame drop `landing'

    return scalar n        = `n'
    return scalar k        = `K'
    return scalar src_n    = `srcN'
    return scalar cc_n     = `ccN'
    return scalar maxdmean = `maxdmean'
    return scalar maxdrho  = `maxdrho'
    return scalar dupes    = `dupes'
end

version 16
mata:
void _synthgen_engine(string scalar vlist, string scalar touse,
                      string scalar cc, real scalar K, real scalar n,
                      string scalar RES, string scalar MISSRATE)
{
    string rowvector vars
    real matrix X, Z, R, L, out
    real colvector x, z, u, idx, srt
    real scalar j, N, i, lambda
    real rowvector missrate

    vars = tokens(vlist)
    X = st_data(., vars, touse)
    X = X :/ (X :< .)          // extended missing values become .
    N = rows(X)
    missrate = J(1, K, 0)

    // normal scores per column (nonmissing), for the correlation structure
    Z = J(N, K, .)
    for (j = 1; j <= K; j++) {
        x = X[., j]
        missrate[j] = sum(x :== .) / N
        srt = selectindex(x :!= .)
        z = J(N, 1, .)
        if (rows(srt) > 0) {
            real colvector xv, rk
            xv = x[srt]
            rk = _synthgen_ranks(xv)
            z[srt] = invnormal((rk :- 0.5) :/ rows(xv))
        }
        Z[., j] = z
    }

    // correlation of normal scores on complete cases, ridge to PD
    real colvector ccidx
    ccidx = selectindex(rowmissing(Z) :== 0)
    if (K == 1) {
        R = I(1)
        L = I(1)
    }
    else {
        R = correlation(Z[ccidx, .])
        // a constant variable has no correlation; draw it independently
        if (hasmissing(R)) {
            R = editmissing(R, 0)
            R = R - diag(diagonal(R)) + I(K)
        }
        // blend toward the identity until the matrix is safely PD
        lambda = 0
        while (min(symeigenvalues(_synthgen_blend(R, lambda))) < 1e-8) {
            lambda = (lambda == 0 ? 1e-6 : lambda * 10)
            if (lambda >= 1) break
        }
        R = _synthgen_blend(R, min((lambda, 1)))
        L = cholesky(R)
    }

    // joint normal draw -> uniforms -> empirical quantiles of each margin
    real matrix draw
    draw = rnormal(n, K, 0, 1)
    if (K > 1) draw = draw * L'
    out = J(n, K, .)
    for (j = 1; j <= K; j++) {
        real colvector src, uu
        src = sort(select(X[., j], X[., j] :!= .), 1)
        if (rows(src) == 0) continue
        uu = normal(draw[., j])
        idx = ceil(uu :* rows(src))
        idx = rowmax((idx, J(n, 1, 1)))
        idx = rowmin((idx, J(n, 1, rows(src))))
        out[., j] = src[idx]
    }

    st_matrix(RES, out)
    st_matrix(MISSRATE, missrate)
}

real colvector _synthgen_ranks(real colvector x)
{
    // average ranks (ties share their mean rank)
    real colvector ord, rk
    real scalar i, j0, j1
    ord = order(x, 1)
    rk = J(rows(x), 1, .)
    i = 1
    while (i <= rows(x)) {
        j0 = i
        j1 = i
        while (j1 < rows(x)) {
            if (x[ord[j1 + 1]] == x[ord[j0]]) j1++
            else break
        }
        rk[ord[|j0 \ j1|]] = J(j1 - j0 + 1, 1, (j0 + j1) / 2)
        i = j1 + 1
    }
    return(rk)
}

real matrix _synthgen_blend(real matrix R, real scalar lambda)
{
    return((1 - lambda) * R + lambda * I(rows(R)))
}

// variable labels and value labels, copied without macro expansion
void _synthgen_labels(string rowvector vars, string scalar landing)
{
    string scalar cur, vl, lab
    real scalar j
    real colvector val
    string colvector txt

    cur = st_framecurrent()
    for (j = 1; j <= cols(vars); j++) {
        lab = st_varlabel(vars[j])
        vl = st_varvaluelabel(vars[j])
        val = J(0, 1, .)
        txt = J(0, 1, "")
        if (vl != "") {
            if (st_vlexists(vl)) st_vlload(vl, val, txt)
        }
        st_framecurrent(landing)
        st_varlabel(vars[j], lab)
        if (rows(val)) {
            st_vlmodify(vl, val, txt)
            // -label values- also widens the display format to the labels
            stata("label values " + vars[j] + " " + vl)
        }
        st_framecurrent(cur)
    }
}

void _synthgen_receipt(string scalar vlist, string scalar touse,
                       string scalar landing, real scalar K,
                       string scalar D)
{
    string rowvector vars
    real matrix XS, XT, ZS, ZT, RS, RT
    real scalar j, dmean, drho
    real colvector s, t

    vars = tokens(vlist)
    XS = st_data(., vars, touse)
    XS = XS :/ (XS :< .)
    string scalar cur
    cur = st_framecurrent()
    st_framecurrent(landing)
    XT = st_data(., vars)
    st_framecurrent(cur)

    dmean = 0
    ZS = J(rows(XS), K, .)
    ZT = J(rows(XT), K, .)
    for (j = 1; j <= K; j++) {
        s = select(XS[., j], XS[., j] :!= .)
        t = select(XT[., j], XT[., j] :!= .)
        if (rows(s) > 1 & rows(t) > 0 & min(s) < max(s)) {
            real scalar gap
            gap = abs(mean(t) - mean(s)) / sqrt(variance(s))
            if (gap > dmean) dmean = gap
        }
        // normal scores for rank-correlation comparison
        real colvector is, it
        is = selectindex(XS[., j] :!= .)
        it = selectindex(XT[., j] :!= .)
        if (rows(is) > 0) ZS[is, j] = invnormal((_synthgen_ranks(XS[is, j]) :- 0.5) :/ rows(is))
        if (rows(it) > 0) ZT[it, j] = invnormal((_synthgen_ranks(XT[it, j]) :- 0.5) :/ rows(it))
    }
    drho = .
    if (K > 1) {
        RS = correlation(ZS[selectindex(rowmissing(ZS) :== 0), .])
        RT = correlation(ZT[selectindex(rowmissing(ZT) :== 0), .])
        // the diagonal says nothing; missing when no pair can be compared
        RS = abs(RS - RT)
        _diag(RS, .)
        drho = max(RS)
    }
    st_matrix(D, (dmean, drho))
}
end
