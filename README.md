# Did TPASS bring new riders to Taiwan Railway?

Group 1, Programming for Business Analytics (NTHU, fall 2026): Aramis Palacios, Adrian Warg, Tell Becker.

On July 1, 2023, Taiwan's TPASS monthly passes began to cover Taiwan Railway (TRA) trains in 11 counties, which we call the July counties. In the other 8 counties with TRA stations, the later counties, TPASS covered TRA from October 2023 or January 2024. We ask whether TPASS brought new riders to TRA.

We compare the change in daily entries from May–June to July–September 2023 at stations in the July counties with the same change in the later counties, and subtract the same comparison for 2017–2019, summers without TPASS (a triple difference). With stations weighted by their usual entries, entries at July-county stations rose 1.5% more than this comparison predicts, with a 95% confidence interval from −0.8% to +4.4% (p = 0.18); total entries rose 2.2% (0.0% to +4.4%). These use ERA5 weather (spec v3). Milestone 4 (`milestones/milestone4.pdf`) reports the same model with the earlier weather data: 1.4% (−1.2% to +4.8%) and 2.1% (−0.3% to +4.5%). So TPASS raised TRA entries by at most about 4.5% in its first three months.

## How to run

1. Install R 4.6 and RStudio (RStudio includes Quarto, which renders the documents).
2. Open `pba-project-group1.Rproj`. renv starts on its own. Run `renv::restore()` once to install the package versions in `renv.lock`. On Windows it installs ready-built packages from the Posit Package Manager snapshot of December 1, 2026, so no compilers are needed (tested with an empty package cache: 147 packages in about two minutes). We have not tested macOS; if `renv::restore()` asks to compile a package there, install the Xcode command line tools (`xcode-select --install`).
3. Run `source("run_all.R")`. It runs the scripts in `R/` in order, then renders the documents listed in `_quarto.yml` if Quarto is on the path (the Render button in RStudio also works).

The processed data are in git, so the first run downloads only the TRA files and the holiday calendars again (about 18 MB) and skips the weather and fare downloads. The analysis script alone takes about 8 minutes, most of it in the bootstrap. A run from scratch on a clean copy, with every download, took 23 minutes (December 2, 2026), plus 3 minutes for `renv::restore()`.

Two inputs are typed by hand: `data/tpass_dates.csv`, the date TPASS began to cover TRA in each county, with one or two sources per row, and `data/source_figures.csv`, the published figures used in question 2 (pass share, emission factors, elasticities), with the page of each. The scripts create every other file in `data/` and `output/`, except `milestones/milestone4_tables/`, which keeps the tables Milestone 4 reports.

## Files

```
R/00_setup.R               packages, folders, download helper, TPASS start dates
R/01_download_tra.R        TRA entries per station and day from 2015, and the station list
R/02_download_controls.R   holiday calendar, rail distance to the hubs, weather
R/03_build_panel.R         data/stations.csv and data/station_day.csv.gz
R/04_analysis.R            regressions and checks, saved in output/tables/ (results.csv has every estimate)
R/05_figures.R             figures, saved in output/figures/ (1-4: Milestone 3; 5-6: regression results)
R/06_significance.R        what an effect of this size means: added trips, money, CO2 (question 2; figure 7)
R/07_income.R              township income of each station, and what an income test could detect (question 3)
R/08_air_quality.R         air-quality monitor data, and what an air-quality test could detect (question 4)
R/09_download_outcomes.R   fuel sales, road crashes and home sales (spec v4)
R/10_sdid.R                synthetic difference-in-differences on the spring 2023 path (check 18)
R/11_follow_ups.R          days off against workdays, gasoline, crashes, and the house-price figure (figure 8)
R/wild_boot.R              the wild cluster bootstrap used by 04, 07 and 08
data/                      processed data (in git)
data/source_figures.csv    figures typed from the official evaluation and the literature, with pages
data-raw/                  raw downloads (not in git; the scripts download them again)
output/                    figures and tables
milestones/                Milestone 3 (first visualization) and 4 (first analysis), .qmd and .pdf
milestones/milestone4_tables/  the two result tables Milestone 4 reports (spec v2 weather, December 4)
analysis_plan.md           the estimates and checks, decided before each run, with dated changes
references.bib, apa.csl    sources cited in the documents and the plan, and the APA citation style
_quarto.yml                runs the documents' R code from the project root, so renv and the paths work
run_all.R                  runs every script in order
```

## Data sources

| Data | Source | Script |
|---|---|---|
| TRA daily entries per station, 2005 to now | [data.gov.tw #8792](https://data.gov.tw/dataset/8792) | `01_download_tra.R` |
| TRA station list (codes, addresses, coordinates) | [data.gov.tw #33425](https://data.gov.tw/dataset/33425) | `01_download_tra.R` |
| Government office calendar (holidays) | [data.gov.tw #14718](https://data.gov.tw/dataset/14718) | `02_download_controls.R` |
| TRA fares and rail distances | [data.gov.tw #6998](https://data.gov.tw/dataset/6998) | `02_download_controls.R` |
| Daily weather (rain, wind gusts) | [Open-Meteo historical API](https://open-meteo.com/) | `02_download_controls.R` |
| Hourly air quality at the environment ministry's monitors (spec v3) | [data.gov.tw #151824](https://data.gov.tw/dataset/151824) | `08_air_quality.R` |
| Township income per tax unit, tax year 2022 | [data.gov.tw #103066](https://data.gov.tw/dataset/103066) | `07_income.R` |
| Gasoline and diesel sales by county and month (spec v4) | [data.gov.tw #8849](https://data.gov.tw/dataset/8849) | `09_download_outcomes.R` |
| Casualty road crashes, 2018, 2019 and 2023 (spec v4) | data.gov.tw [#158862](https://data.gov.tw/dataset/158862), [#158863](https://data.gov.tw/dataset/158863), [#167905](https://data.gov.tw/dataset/167905) | `09_download_outcomes.R` |
| Actual-price registration of home sales, 2022–2025 files (spec v4) | [Ministry of the Interior](https://plvr.land.moi.gov.tw/) | `09_download_outcomes.R` |
| TRA passenger-km and passengers by train class | data.gov.tw [#45069](https://data.gov.tw/dataset/45069), [#30529](https://data.gov.tw/dataset/30529) | `06_significance.R` |
| TPASS start date for each county | News reports and the official evaluation (IOT, 2026), one source per row | `data/tpass_dates.csv` (typed by hand) |

Every download is recorded in `data/manifest_downloads.csv` with its URL, download date, size and MD5 checksum. All data are open government data.

TRA files before April 23, 2019 use other station codes. `R/01_download_tra.R` matches those stations to today's codes by name; more than 99.99% of the entries from 2015 on match.

Open-Meteo changed its rain data for 2019 and 2023 after our download in October 2026, because our request does not name a weather model. A fresh weather download therefore moves the estimates by up to 0.1 percentage point. Spec v3 (`analysis_plan.md`) switches to ERA5 (`models=era5`) and downloads all four years together.

## AI use

We used Claude (Anthropic), an AI assistant, as the course AI policy allows. It moved our pilot code into this repository, scripted the downloads, collected the sources for the TPASS start dates, and drafted the figures and the Milestone 3 text. On November 6, 2026 it rewrote that text and the figures in plainer language. On November 10, 2026, after the team's comments, it made the second version of Milestone 3: four figures in the style of the class code, with TRA data from 2015. On November 16, 2026 it reorganized the repository: it removed the first Milestone 3 draft and its eight figures (they remain in the git history), moved the name matching of pre-2019 station codes into `01_download_tra.R`, and merged the figure code into one script. The same day, at our request, it drafted `analysis_plan.md` (2017–2019 as the years without TPASS, a total-entries estimate, timing, regional, border, east-coast and storm checks), downloaded the weather for 2017 and 2018, rewrote the bootstrap to handle weights, ran the analysis once and drew figures 5 and 6. On December 2, 2026 it built Milestone 4 from the results, moved the milestones into `milestones/`, removed the Taipei MRT analysis, renumbered the scripts, updated the R packages so that `renv::restore()` works without compilers, and checked that a run from scratch on a clean copy reproduces the results.
