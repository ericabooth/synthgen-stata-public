# synthgen

Generate a **synthetic dataset** in Stata: a file that resembles the source in each variable's distribution and in the rank correlations between variables, so an outside collaborator can write and test code against realistic data while the real records never leave the secure environment. It draws new rows rather than copying source rows, but a drawn row can match a real record by chance, especially when the variables are coarse; each run counts how many do.

```stata
sysuse nlsw88, clear
synthgen wage grade tenure age hours, frame(synth) seed(20260730)
frame synth: summarize
```

## What it does

- **Empirical margins.** Every synthetic value is a value observed in the source, drawn at random with the source's frequencies, so minimums, maximums, and category codes are always respected, and value and variable labels are copied to the synthetic file. Means and shares differ from the source by chance, and the receipt reports the largest mean gap.
- **Approximate rank correlations.** A Gaussian copula correlates normal scores on the source's complete cases and maps the joint draw back through each variable's empirical quantiles, so Spearman correlations are approximated, and the receipt reports the largest gap. Correlations that involve a variable with few distinct values come out weaker than in the source.
- **Missingness re-imposed** per variable, independently of the other variables. Extended missing values become `.`.
- **Input checks with no override.** String variables are refused (encode categories first); numeric variables whose nonmissing values are all distinct are refused as ID-shaped, because synthetic identifiers are a re-identification hazard. The rule applies to variables with more than 10 nonmissing values and looks only at distinctness, so a continuous variable whose values happen to be all distinct (for example `price` in `sysuse auto`) is refused too; leave it out of the varlist.
- **A utility-and-safety receipt** on every run: worst standardized mean gap, worst pairwise rank-correlation gap, and the count of synthetic rows that exactly duplicate a real record, which is the count to report in a data-sharing agreement's synthetic-release clause.

## Syntax and options

```stata
synthgen [varlist] [if] [in], [saving(filename[, replace]) frame(name) n(#) seed(#) noreport]
```

With no varlist, every numeric variable is used.

| Option | Meaning |
| ------ | ------- |
| `saving(filename[, replace])` | write the synthetic rows to a `.dta` file (quote a path with spaces or commas) |
| `frame(name)` | copy the synthetic rows into a frame (not the current frame) |
| `n(#)` | number of synthetic rows; default (or `n(0)`) is the source size; negative is an error |
| `seed(#)` | random-number seed, for a reproducible draw; a positive integer (0 or a negative number is ignored) |
| `noreport` | suppress the utility-and-safety receipt |

At least one of `saving()` and `frame()` is required.

## Stored results

| Result | Meaning |
| ------ | ------- |
| `r(n)` | synthetic rows generated |
| `r(k)` | variables synthesized |
| `r(src_n)` | source observations used |
| `r(cc_n)` | complete cases used to estimate the rank correlations |
| `r(maxdmean)` | worst standardized mean gap |
| `r(maxdrho)` | worst pairwise rank-correlation gap, computed on normal scores (ranks turned into standard normal values); missing when no pair can be compared |
| `r(dupes)` | synthetic rows duplicating a real record |

## Install

```stata
ssc install synthgen
```

To install the development version from this repository instead:

```stata
net install synthgen, from("https://raw.githubusercontent.com/ericabooth/synthgen-stata-public/main/") replace
discard
which synthgen
help synthgen
```

## Requirements

Stata 16 or newer (frames). No Python or other external dependencies.

## Testing

`test_synthgen.do` is the package's battery (refusals, shape/range/label checks, utility tolerances, seed determinism, missing-share preservation, categorical snapping). Run it from the package folder:

```stata
do test_synthgen.do
```

## Changes

- **1.0.7** (2026-12-27): a quoted `saving()` filename may contain a comma.
- **1.0.6** (2026-12-27): `r(maxdrho)` is missing when no rank correlation can be computed, and `saving()` is written before `frame()` is replaced.
- **1.0.5** (2026-12-27): constant variables and extended missing values are accepted, and labels are copied character by character. The help file states the minimum number of observations and how ties affect correlations.
- **1.0.4** (2026-12-25): the data label of the synthetic file says that a row can match a real record.
- **1.0.3** (2026-12-11): documentation update. A drawn row can match a real record by chance, and each run counts those rows.
- **1.0.2** (2026-11-09): value labels are copied without extra files or messages. `frame()` must name a frame other than the current one, and `n()` must not be negative. The README lists the options and stored results.
- **1.0.1** (2026-11-09): `saving()` accepts a path with spaces and `replace`, and is checked before any rows are drawn.
- **1.0.0** (2026-07-30): first release.

## Companion book

`synthgen` is used in Chapter 14 of:

Booth, E. A., and E. Teas. January 2027. *Applied Program Evaluation Using Stata:
A Practical Workflow from Data to Deliverables*. Austin, TX: Applied Evidence Press.
<https://ericabooth.github.io/applied-evaluation-stata/>

## Authors

Eric A. Booth, Sr Researcher, Texas 2036 (eric.a.booth@gmail.com)

Elizabeth Teas, Sr Research Scientist, Far Harbor, LLC (easohns@gmail.com)

Issues and PRs welcome.

## License

MIT. See [LICENSE](LICENSE).
