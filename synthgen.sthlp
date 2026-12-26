{smcl}
{* *! version 1.0.7 27dec2026}{...}
{hi:help synthgen}{...}
{right:v 1.0.7}
{hline}

{title:Title}

{phang}
{bf:synthgen} {hline 2} generate a rank-preserving synthetic stand-in dataset


{title:Syntax}

{p 8 16 2}
{cmd:synthgen} [{varlist}] {ifin} {cmd:,}
[{opt sav:ing(filename[, replace])} {opt fr:ame(name)}
{opt n(#)} {opt se:ed(#)} {opt norep:ort}]

{p 4 6 2}
At least one of {opt saving()} and {opt frame()} is required: state where the
synthetic rows are written.  {it:varlist} defaults to every numeric variable.


{title:Description}

{pstd}
{cmd:synthgen} builds a synthetic dataset that resembles the source in each
variable's distribution and in the rank correlations between variables, so an
outside collaborator can write and test code against realistic data while the
real records never leave the secure environment.  It draws new rows rather
than copying source rows, but a drawn row can match a real record by chance,
especially when the variables are coarse; each run counts how many do (see
{help synthgen##receipt:The receipt} below).

{pstd}
The engine is a Gaussian copula with empirical margins.  Every synthetic value
is a value that occurs in the source, drawn at random with the source's
frequencies, so minimums, maximums, and category codes are always respected.
Means and shares differ from the source by chance.  The association between
variables is approximated through their rank (Spearman) correlations: normal
scores are correlated on the source's complete cases, a joint normal sample is
drawn with that structure, and each margin is mapped back through the source
variable's empirical quantiles.  Each variable's missing-value share is then
re-imposed independently; extended missing values ({cmd:.a} to {cmd:.z}) become
{cmd:.} in the synthetic rows.  Value and variable labels are copied over, and
the data label marks the file as synthetic.  Display formats are not copied, so a
date shows as a number until you format it.

{pstd}
The source needs at least 10 observations and, with more than one variable, at
least 10 complete cases; otherwise {cmd:synthgen} stops with error 2001.

{pstd}
{cmd:synthgen} refuses string variables and identifiers, and no option
overrides the check.  String variables are refused (encode a category first;
a string identifier would copy real identifiers into the synthetic file).  Any
numeric variable whose nonmissing values are all distinct is refused as
ID-shaped: synthesizing an identifier would give fake records real-looking
keys.  The rule applies to variables with more than 10 nonmissing values and
looks only at distinctness, so it also
refuses a continuous variable whose values happen to be all distinct, such as
{cmd:price} in {cmd:sysuse auto} or a county-level average; leave such a
variable out of the varlist.


{title:Options}

{phang}
{opt saving(filename[, replace])} writes the synthetic rows to a {bf:.dta}
file ({bf:.dta} is added when {it:filename} has no extension).  Quote a
{it:filename} that contains spaces or commas.  {cmd:replace} is the only suboption;
without it an existing file is an error (602), checked before any rows are
drawn.  With it, the named file is overwritten, even if it is the source file, so
give the synthetic file its own name.  A leading {cmd:~} is expanded from {cmd:HOME}.

{phang}
{opt frame(name)} copies the synthetic rows into a frame, replacing it if it
exists.  It cannot name the current frame, which contains the source data
(error 110, checked before any work).

{phang}
{opt n(#)} sets the number of synthetic rows; the default (or {cmd:n(0)})
is the source sample size.  A negative number is an error (198).

{phang}
{opt seed(#)} sets the random-number seed, making the draw reproducible.  Give
a positive integer; 0 or a negative number is ignored.

{phang}
{opt noreport} suppresses the utility-and-safety report.


{marker receipt}{...}
{title:The receipt}

{pstd}
Every run prints (and returns) a utility-and-safety receipt: the worst
standardized mean gap between source and synthetic variables, the worst gap
in pairwise rank correlations, computed on normal scores (ranks turned into
standard normal values), and the count of synthetic rows that duplicate
a real record on the synthesized variables.  A duplicate is not automatically
a leak when the variables are coarse, but it is the first thing to check, and
the count belongs in the data-sharing agreement's synthetic-release clause.


{title:Remarks}

{pstd}
A synthetic file is for writing and testing code, not a substitute for the
real analysis, and synthetic does not automatically mean safe: run a
re-identification scan (for example {helpb riskscan}) on the synthetic file
before you share it, inspect the rows the receipt counts as duplicates of a
real record (a duplicate of a rare source combination is the risky kind), and
describe in the sharing agreement the generator and the checks you ran.  Do
not promise that no synthetic record corresponds to a real person unless a
disclosure assessment of that file supports it.

{pstd}
Limitations: associations are approximated through rank
correlations, so strongly non-monotone relationships are attenuated.  Correlations
that involve a variable with few distinct values are also weaker than in the
source, because tied values share one normal score: in a test with 0/1
variables, a correlation of 0.80 in the source was 0.58 in the synthetic rows.
{cmd:r(maxdrho)} reports the largest gap.
Missingness is re-imposed independently per variable, so missingness patterns
that depend on other variables are not reproduced.


{title:Examples}

{phang}{cmd:. sysuse nlsw88, clear}{p_end}
{phang}{cmd:. synthgen wage grade tenure age hours, frame(synth) seed(20260730)}{p_end}
{phang}{cmd:. frame synth: summarize}{p_end}

{phang}{cmd:. synthgen race married collgrad industry wage, saving(synth_share.dta, replace) seed(1)}{p_end}


{title:Stored results}

{pstd}{cmd:synthgen} stores the following in {cmd:r()}:{p_end}

{synoptset 15 tabbed}{...}
{p2col 5 15 19 2: Scalars}{p_end}
{synopt:{cmd:r(n)}}synthetic rows generated{p_end}
{synopt:{cmd:r(k)}}variables synthesized{p_end}
{synopt:{cmd:r(src_n)}}source observations used{p_end}
{synopt:{cmd:r(cc_n)}}complete cases used to estimate the rank correlations{p_end}
{synopt:{cmd:r(maxdmean)}}worst standardized mean gap{p_end}
{synopt:{cmd:r(maxdrho)}}worst pairwise rank-correlation gap, on normal
scores; missing when no pair has a correlation in both the source and the
synthetic rows (one variable, or constant variables){p_end}
{synopt:{cmd:r(dupes)}}synthetic rows duplicating a real record{p_end}


{title:Companion book}

{pstd}
{cmd:synthgen} is used in Chapter 14 of:

{phang}
Booth, E. A., and E. Teas.  January 2027.
{it:Applied Program Evaluation Using Stata: A Practical Workflow from Data to}
{it:Deliverables}.  Austin, TX: Applied Evidence Press.
{browse "https://ericabooth.github.io/applied-evaluation-stata/"}{p_end}


{title:Authors}

{pstd}
Eric A. Booth, Sr Researcher, Texas 2036 ({browse "mailto:eric.a.booth@gmail.com":eric.a.booth@gmail.com}){break}
Elizabeth Teas, Sr Research Scientist, Far Harbor, LLC ({browse "mailto:easohns@gmail.com":easohns@gmail.com})


{title:Also see}

{psee}
Help: {helpb riskscan}, {helpb frames}
{p_end}
