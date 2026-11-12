# pba-project-group1

## Authors:
Aramis Palacios, Adrian Warg, Tell Becker

Main Ideas: work on open data, preferrably in Taiwan

## Project: did TPASS bring new riders to Taiwan Railway?

On July 1, 2023, Taiwan's TPASS commuter passes began to cover Taiwan Railway (TRA) trains in 11 counties; more counties followed in October 2023 and January 2024. We ask whether this created new TRA trips (H1), and whether some of them came from the Taipei MRT (H2).

We compare TRA stations in the 11 counties where TPASS covered TRA from July 1, 2023 (the July counties) with stations in the 8 counties where it came later (the later counties). For each group we take the change in entries from May–June to July–September 2023, then subtract the same comparison for 2019, a year without TPASS. This is a triple difference. The regression has station-by-year and date fixed effects and rain and wind controls, and its confidence interval comes from a wild bootstrap by county.

Milestone 3 (first visualization) is `milestone3_v2.qmd`, rendered as `milestone3_v2.html` and `milestone3_v2.pdf`. Its four figures are in `output/figures/m3_v2/`, drawn by `R/07_figures_m3_v2.R`. It compares the summer of 2023 with the same weeks of 2017, 2018 and 2019 and finds no jump in entries when TPASS started. The first draft, `milestone3.qmd` with eight figures and the regression results (+0.2%, 95% interval −6.2% to +6.9%), is kept for comparison.

## How to run

1. Open `pba-project-group1.Rproj` in RStudio. renv activates on its own. On a new computer, run `renv::restore()` once to install the package versions in `renv.lock`.
2. Run `source("run_all.R")`. It downloads the data, builds the panel, runs the analysis and draws the figures. The first run takes about an hour (slow weather API and 3.6 GB of MRT files); later runs take a few minutes.
3. Render `milestone3_v2.qmd` with the Render button in RStudio.

## Folders

| Folder | What is in it | In git? |
|---|---|---|
| `R/` | `00_setup.R` (shared settings) and the numbered scripts, run in order | yes |
| `data-raw/` | Raw downloads, re-created by the scripts | no |
| `data/` | Processed data, the TPASS start dates with sources, and the download manifest | yes |
| `output/` | `figures/` and `tables/` | yes |
| `renv/`, `renv.lock` | Package versions (renv keeps its own library out of git) | yes |

## Data sources

| Data | Source | Script |
|---|---|---|
| TRA daily entries per station, 2005 to now | [data.gov.tw #8792](https://data.gov.tw/dataset/8792) | `01_download_tra.R` |
| TRA station list (codes, addresses, coordinates) | [data.gov.tw #33425](https://data.gov.tw/dataset/33425) | `01_download_tra.R` |
| Government office calendar (holidays) | [data.gov.tw #14718](https://data.gov.tw/dataset/14718) | `02_download_controls.R` |
| TRA fares and rail distances | [data.gov.tw #6998](https://data.gov.tw/dataset/6998) | `02_download_controls.R` |
| Daily weather (rain, wind gusts) | [Open-Meteo historical API](https://open-meteo.com/) | `02_download_controls.R` |
| County boundaries | Ministry of the Interior ([data.gov.tw #7442](https://data.gov.tw/dataset/7442)), GeoJSON from [kiang/taiwan_basecode](https://github.com/kiang/taiwan_basecode) | `02_download_controls.R` |
| Taipei MRT trips by hour and station pair | [data.gov.tw #128506](https://data.gov.tw/dataset/128506) | `03_download_mrt.R` |
| TPASS start date for each county | News reports and the official evaluation (IOT, 2026), one source per row | `data/tpass_dates.csv` (by hand) |

Every download is recorded in `data/manifest_downloads.csv`, with its URL, download date, size and MD5 checksum. The data are open government data.

TRA files before April 23, 2019 use another station-code system. `R/07_figures_m3_v2.R` matches those stations to today's codes by name (more than 99.99% of entries from 2015 on match).

## AI use

We used Claude (Anthropic), an AI assistant, as the course AI policy allows. It moved our pilot code into this repository, scripted the downloads, collected the sources for the TPASS start dates, and drafted the figures and the Milestone 3 text. On November 6, 2026 it rewrote that text and the figures in plainer language. On November 10, 2026, after the team's comments, it made the second version of Milestone 3: four figures in the style of the class code, with TRA data from 2015.
