# Did TPASS raise Taiwan Railway trips?

Group 1, Programming for Business Analytics (NTHU, fall 2026): Aramis Palacios, Adrian Warg, Tell Becker.

On July 1, 2023, Taiwan's TPASS monthly passes began to cover Taiwan Railway (TRA) trains in 11 counties, the July counties. In the other 8 counties with TRA stations, the later counties, they covered TRA from October 2023 or January 2024. We compare the change in daily entries from May–June to July–September at 183 stations in the two groups, in 2023 and in 2017–2019, three summers without TPASS (a triple difference).

Entries at July-county stations rose 1.5% more than this comparison predicts (95% CI −0.8% to +4.4%, p = 0.18). So TPASS raised TRA entries there by at most about 4.4% in its first three months, and most trips made with a pass would have been made anyway. The paper is `paper/index.pdf` and the slides are `slides/slides.pdf`.

## Links

- Report (Overleaf): https://www.overleaf.com/project/6b0bdf92bda13a6c604b0f04/share#35caa6094e323faaa0fb7edc254c57632a029564ccbc3289
- Presentation (Google Slides): https://docs.google.com/presentation/d/1cQGQe4c29I3rDDN9OXoyNEpPpFCzjs0o9JxlTmwV9EI/edit?slide=id.p1#slide=id.p1

## How to run

1. Install R 4.6 and RStudio. RStudio includes Quarto, which renders the paper and the slides.
2. Open `pba-project-group1.Rproj` and run `renv::restore()` once. It installs the package versions in `renv.lock`. On Windows the packages come ready-built, so no compilers are needed (about 3 minutes). On macOS, if a package needs compiling, install the Xcode command line tools (`xcode-select --install`).
3. Run `source("run_all.R")`. It runs the scripts in `R/` in order, then renders the documents listed in `_quarto.yml` if Quarto is on the path. Otherwise open a `.qmd` file and press Render.

The processed data are in git, so a first run downloads only the TRA files and a few small tables again (about 20 MB). The scripts take about 20 minutes (19 on December 10, 2026), most of it in the bootstrap of `R/04_analysis.R`.

Two inputs are typed by hand: `data/tpass_dates.csv`, the date TPASS began to cover TRA in each county, with sources, and `data/source_figures.csv`, the figures taken from the official evaluation and the literature, with pages. The scripts make every other file in `data/` and `output/`.

## Files

```
R/00_setup.R               packages, folders, download helper, weather bins, TPASS start dates
R/01_download_tra.R        TRA entries per station and day from 2015, and the station list
R/02_download_controls.R   holiday calendar, rail distance to the hubs, weather
R/03_build_panel.R         data/stations.csv and data/station_day.csv.gz
R/04_analysis.R            the main estimates and the checks (output/tables/results.csv)
R/05_figure_data.R         monthly entries, and the weekly gap between the two groups
R/06_significance.R        what the effect size means: added trips, pass trips made anyway, CO2
R/07_income.R              township income of each station, and who gets the money
R/08_air_quality.R         air-quality monitors, and what an air-quality test could detect
R/09_download_outcomes.R   fuel sales and road crashes
R/10_sdid.R                synthetic difference-in-differences on the spring 2023 path
R/11_follow_ups.R          days off against workdays (H2), gasoline sales (H3), crashes
R/12_figures.R             every figure in the paper and the slides
R/13_pretest_placebo.R     the event-study pre-test in the summers without TPASS
R/wild_boot.R              the wild cluster bootstrap by county
data/                      processed data (in git)
data-raw/                  raw downloads (not in git)
output/tables/             every result the paper and the slides report
output/figures/            the paper's figures, and the slide versions in slides/
paper/index.qmd            the paper (index.pdf and index.html are rendered from it)
slides/slides.qmd          the slides (Beamer), with their style in slides/theme.tex
milestones/                Milestones 3 and 4, with copies of the tables and figures they report
analysis_plan.md           the estimates and checks, written before each run, with dated changes
references.bib, apa.csl    the references and the citation style
_quarto.yml                runs the documents' R code from the project root
run_all.R                  runs every script in order
```

## Data sources

| Data | Source | Script |
|---|---|---|
| TRA daily entries per station, 2005 to now | [data.gov.tw #8792](https://data.gov.tw/dataset/8792) | `01_download_tra.R` |
| TRA station list (codes, addresses, coordinates) | [data.gov.tw #33425](https://data.gov.tw/dataset/33425) | `01_download_tra.R` |
| Government office calendar (holidays) | [data.gov.tw #14718](https://data.gov.tw/dataset/14718) | `02_download_controls.R` |
| TRA fares and rail distances | [data.gov.tw #6998](https://data.gov.tw/dataset/6998) | `02_download_controls.R` |
| Daily rain, wind gusts and maximum temperature (ERA5, and Open-Meteo's default model for the Milestone 4 estimate) | [Open-Meteo historical API](https://open-meteo.com/) | `02_download_controls.R` |
| Hourly air quality at the environment ministry's monitors | [data.gov.tw #151824](https://data.gov.tw/dataset/151824) | `08_air_quality.R` |
| Township income per tax unit, tax year 2022 | [data.gov.tw #103066](https://data.gov.tw/dataset/103066) | `07_income.R` |
| Gasoline and diesel sales by county and month | [data.gov.tw #8849](https://data.gov.tw/dataset/8849) | `09_download_outcomes.R` |
| Casualty road crashes, 2018, 2019 and 2023 | data.gov.tw [#158862](https://data.gov.tw/dataset/158862), [#158863](https://data.gov.tw/dataset/158863), [#167905](https://data.gov.tw/dataset/167905) | `09_download_outcomes.R` |
| TRA passenger-km and passengers by train class | data.gov.tw [#45069](https://data.gov.tw/dataset/45069), [#30529](https://data.gov.tw/dataset/30529) | `06_significance.R` |
| TPASS start date for each county | News reports and the official evaluation (IOT, 2026) | `data/tpass_dates.csv` (typed by hand) |

Every download is recorded in `data/manifest_downloads.csv` with its URL, download date, size and MD5 checksum. All data are open government data.

TRA files before April 23, 2019 use other station codes. `R/01_download_tra.R` matches those stations to today's codes by name, and more than 99.99% of the entries from 2015 on match.

## Course topics in this project

| Week | Course topic | Where the project uses it |
|---|---|---|
| 1 | R, RStudio and reproducible reports with Quarto | `run_all.R`, the milestones, the paper and the slides in Quarto, and packages pinned with renv |
| 2 | Plots layer by layer with ggplot2 | every figure, `R/12_figures.R` |
| 3 | Wrangling rows, columns and groups with dplyr | the station-day panel, `R/03_build_panel.R` |
| 4–5 | Causal effects, DAGs and what to control for | the triple difference, and the causal diagram with its adjustment set (dagitty), `R/12_figures.R` |
| 7 | Writing functions, pivoting and joining | weather, holidays, income, fuel and crash data joined to stations and counties (`03`, `07`, `09`), the weekly gap pivoted wide (`05`), and the bootstrap as a function (`R/wild_boot.R`) |
| 8 | Loops | the bootstrap draws and the permutation over county assignments (`R/wild_boot.R`, `04`) |
| 9–10 | Linear and multiple regression with categorical predictors | the main regression: station-by-year and date dummies are categorical predictors (`04`) |
| 11 | Sampling distributions | placebo years: how much a summer moves without TPASS (`04`) |
| 12 | The bootstrap and confidence intervals | the wild cluster bootstrap by county and its intervals (`R/wild_boot.R`) |
| 13 | Hypothesis tests and power | the permutation test over all 75,582 ways to pick the July counties, and the smallest detectable effect (`04`) |
| 14–15 | Standard errors and uncertainty for regression coefficients | the jackknife by county for the Poisson estimate (`04`), and an interval for every estimate in `output/tables/results.csv` |
| all | git and GitHub | this repository |

## AI use

We used Claude (Anthropic), an AI assistant, as the course AI policy allows. It moved our pilot code into this repository, scripted the downloads, collected the sources for the TPASS start dates, and drafted the figures and the Milestone 3 text. On November 6, 2026 it rewrote that text and the figures in plainer language. On November 10, 2026, after the team's comments, it made the second version of Milestone 3: four figures in the style of the class code, with TRA data from 2015. On November 16, 2026 it reorganized the repository: it removed the first Milestone 3 draft and its eight figures (they remain in the git history), moved the name matching of pre-2019 station codes into `01_download_tra.R`, and merged the figure code into one script. The same day, at our request, it drafted `analysis_plan.md` (2017–2019 as the years without TPASS, a total-entries estimate, timing, regional, border, east-coast and storm checks), downloaded the weather for 2017 and 2018, rewrote the bootstrap to handle weights, ran the analysis once and drew figures 5 and 6. On December 2, 2026 it built Milestone 4 from the results, moved the milestones into `milestones/`, removed the Taipei MRT analysis, renumbered the scripts, updated the R packages so that `renv::restore()` works without compilers, and checked that a run from scratch on a clean copy reproduces the results.
