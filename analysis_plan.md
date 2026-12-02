# Analysis plan

Written on November 16, 2026, before the final run of `R/05_analysis.R` (now `R/04_analysis.R`; spec v2). Any change after this date goes in the last section, with the reason.

## Questions

- H1: Did TPASS coverage of TRA trains from July 1, 2023 raise the number of trips on TRA?
- H2: Did some of the extra TRA trips come from the Taipei MRT?

## What we already knew when we wrote this plan

- Spec v1 (2019 as the only year without TPASS, 196 stations, every station weighted equally): +0.2%, with a 95% interval from −6.2% to +6.9% (wild cluster bootstrap by county). Event-study average for weeks 0–12: −0.6%. Savings dose: +1.3% per NT$1,000 a month. MRT corridor: +0.5% (placebo p = 0.82).
- Milestone 3 (2017–2019, 183 stations, figure 3): in weeks 0–12 the July counties fell behind the later counties by 3.3% in 2023, and by 1.7%, 4.0% and 3.8% in 2017, 2018 and 2019. In weeks 10–12 of 2023 the gap was 3.8 percentage points higher than in 2017–2019.
- A scratch comparison of station means against 2017–2019 gave −0.6%.

We had not estimated the change in total entries, the September window, the regional split, or the border, east-coast and storm checks.

## Data and sample

- Outcome: entries per station and day (TRA, data.gov.tw #8792), as log(entries + 1).
- Years: 2023, and 2017, 2018 and 2019 as the years without TPASS. 2020–2022 are left out because of COVID.
- Windows: before is May 1 to June 30, after is July 1 to September 30. The after window ends on September 30 because five of the later counties got TPASS on TRA on October 2, 2023.
- Groups: the July counties (11 counties where TPASS covered TRA from July 1, 2023) and the later counties (8 counties, from October 2, 2023 or January 2024).
- Stations: at least 50 entries a day in 2022, counts on at least 95% of the days in 2019 (from April 23), 2022 and 2023, and counts on at least 95% of the days in the May–September windows of all four years. We expect 183 stations, 120 of them in the July counties. The 13 stations that opened in 2017 or 2018 drop out.
- Controls: rain and wind gust bins at the station's 0.1-degree weather cell (Open-Meteo), and holiday flags from the government office calendar.

## Model

For station i on date t of year y:

log(entries + 1) = β D + δ D2023 + rain bins + gust bins + station-by-year fixed effects + date fixed effects + error

D is 1 for a July-county station in the after window, in any year. D2023 is D in 2023 only. δ is the triple difference: the July counties' summer change relative to the later counties in 2023, minus the same comparison in 2017–2019. We report 100 × (exp(δ) − 1) percent.

## Two estimates, both in the main table

1. Change in total entries (the headline). Each station is weighted by its mean daily entries in May–June of 2017–2019, so the estimate tracks the total number of trips. The savings calculation and the comparison with the official evaluation (+13–14% TRA trips from the year before) are about total trips.
2. Change at a typical station. Every station counts the same, as in spec v1 and Milestone 3.

We chose the headline before running either estimate.

## Inference

- Wild cluster bootstrap by county (19 counties, Webb weights): 9,999 draws for the two main estimates, 999 for each check. The p-value imposes δ = 0; the 95% interval is the unrestricted percentile-t interval.
- Randomization inference: the station-level triple difference for every way to pick 11 of the 19 counties as the July counties (75,582 ways).
- Precision: the smallest effect the design detects 80% of the time with a 5% test, 2.8 bootstrap standard errors (the interval width divided by 3.92).

## How we report the result

If the interval includes zero, we report its upper end as the largest effect the data allow ("TPASS raised TRA entries by at most X% in its first three months"), together with the smallest detectable effect. We turn the upper end of the headline into a share of pass trips that would have happened without TPASS, using the share of TRA trips made on passes in the official evaluation (25–30%).

## Checks

Decided now and all reported. Each runs for both estimates with the county bootstrap (999 draws), except where noted.

1. Each year without TPASS on its own: 2017, 2018, 2019.
2. Without the rain and wind controls.
3. Poisson regression on entries, a second way to estimate the change in total entries (standard errors clustered by county).
4. Without holiday long weekends.
5. Workdays only, and days off only.
6. Timing of the 1280 pass. Taipei's older 1280 pass (MRT and buses, no TRA) stayed valid until August 27, 2023, and Yilan's bus-only pass started on August 28. So: the after window July 1 to August 27 only; and the after window August 28 to September 30 only, without Yilan.
7. Regions: July-county stations in the North, Central and South regions, each compared with all later-county stations.
8. Without Kaohsiung, whose city pass without TRA started on April 27, 2023, before the May–June window.
9. Without Yilan.
10. Without the east coast (Yilan, Hualien, Taitung). TRA's timetable of April 26, 2023 added about 10% express-train capacity on the east and south-link lines ([Mirror Media, April 17, 2023](https://www.mirrormedia.mg/story/20230417edi005)), and summer 2023 was the first summer without quarantine after travel abroad (Taiwan ended it in October 2022). Both could change summer travel to the east coast, which is all in the later counties.
11. Without border stations: stations within 10 km (straight line) of a station in the other group. Riders near the border could cross and board with the pass.
12. Without storm days: county-days when any sample station in the county had wind gusts of 88 km/h or more. That is Beaufort 10, the gust level at which the national rules for typhoon days off (天然災害停止上班及上課作業辦法, article 4) allow a county to close offices and schools. Applied in all four years. There is no open dataset of the closures themselves.
13. Weekly event study for the headline: weeks −8 to 12 from July 1, long weekends left out, standard errors clustered by station (a county cluster matrix has rank at most 18, below the 20 weekly terms). Joint test of the 7 weeks before July 1, and HonestDiD with the smoothness restriction (M = 0, 0.0005, 0.001).
14. Savings dose among July-county stations: the change per NT$1,000 of monthly savings, with region-by-date fixed effects, May to December, every station counting the same.

## H2

As in spec v1: Taipei MRT trips between Nangang, Songshan, Taipei Main and Banqiao compared with other station pairs, 2023 minus 2019, with 2,000 placebo corridors of four other busy stations. The MRT files were downloaded only for 2019 and 2023.

## Not in this analysis

- The 1280 mirror test (TRA and MRT around the 1280 pass launch in April 2018). It needs another 3.6 GB of MRT files. For the comparison with the 1280 pass we cite Liou et al. (2025), who found +4.3% MRT trips.
- New subgroups beyond those listed above.
- 2022 as a year without TPASS (COVID recovery).
- Accidents and air quality.

## Questions for the report (added December 2, 2026)

The main estimate above answers the first question. The others are follow-ups; their models go in spec v3, written before they run.

1. Did TPASS coverage of TRA raise TRA entries in the July counties in July–September 2023?
2. What does an effect of this size mean: in trips per day, in the share of pass trips that would have happened anyway, in public money per added trip, and against the official figure (TRA trips in March and June 2024 were 15.4% and 12.7% above a year earlier; IOT 2026, Table 6.21, p. 202)?
3. Who benefits: do the effect and the savings differ with the income of the station's township, and by region?
4. Did air quality change in the July counties? If the data cannot detect a change, what bound applies?

## TPASS's goals and the SDG targets

The Ministry of Transportation set three policy goals for TPASS: lower commuting costs, more public-transport riders and fewer road accidents (IOT 2026, p. 257). Local plans had to aim at public-transport trips 5% above 2022, fewer private-vehicle trips, and accident or death rates 5% lower (p. 65). SDG wording from the UN's SDG pages (sdgs.un.org, goals 3, 10, 11 and 13).

| TPASS goal | SDG target | What we measure | Strongest claim possible |
|---|---|---|---|
| Lower commuting costs | 11.2 (affordable transport for all, with attention to vulnerable groups and older persons); 10.4 (fiscal policies for greater equality) | Savings per commuter; who receives them, by township income | Calculation and description |
| More public-transport riders | 11.2 | TRA entries | Causal estimate (question 1) |
| Fewer road accidents | 3.6 (deaths and injuries from road traffic) | Not measured | None: the traffic-penalty reform took effect June 30, 2023, one day before TPASS |
| Less air pollution and carbon | 11.6 (air quality in cities; indicator 11.6.2, PM2.5), 3.9, 13.2 | NO2 and PM2.5 at monitors; CO2 at the upper limit | Causal bound (question 4); CO2 is a calculation |

## Why some counties started later

Each region got TPASS when its local plan had been submitted and approved; the central government pays most of the fare discount once a plan is approved (IOT 2026, pp. 19 and 266). The Taoyuan–Hsinchu–Miaoli plan was approved by the Highway Bureau in July 2023 and started on October 2 (CNA, October 11, 2023). Yunlin sent its plan for review in August 2023; in September the reviewers asked for more work on routes, target groups, prices and targets, and the county aimed at January 2024 (CNA, November 9, 2023). The start dates followed these review steps, not TRA ridership in July–September 2023.

## Data for the follow-up questions (screened December 2, 2026)

A variable enters only if it answers one of the questions above or a named threat, can be downloaded by a script, covers the same windows in 2017–2019 and 2023 (outcomes) or is measured before July 2023 (moderators), varies between July and later counties, and fits its time limit.

| Candidate | Result of the check | Decision |
|---|---|---|
| Township income | Fiscal Information Agency, data.gov.tw #103066: income per tax unit (mean, median, quartiles) by village and township, yearly from 2012. Tax year 2022 (filed in 2023, before TPASS). Station addresses in the TRA station list name the township for all 183 sample stations | Use (question 3): median income of the station's township |
| Air quality | Ministry of Environment hourly AQI data (data.gov.tw #151824): NO2, PM2.5 and more for 77 monitors, with county and coordinates, from 2017 on; about 1,200 requests of 1,000 rows for May–September of four years. The quality-checked hourly set (#167835) starts only in 2023, and the county-by-month set (#89030) in August 2021 | Use (question 4), if the smallest detectable effect estimated from 2017–2019 alone is informative; checked before any 2023 data are read |
| Daily maximum temperature | Open-Meteo, the same request as rain and wind | Use as one more check (heat may keep people from walking to stations) |
| CO2 | IOT emission factors and survey shares | Use, as a calculation at the upper limit |
| TRA timetables (trains per station-day) | No historical timetables for 2017–2019 found in open data | Leave out; the east-coast check covers the April 26, 2023 timetable |
| Share of residents aged 65 and over | Not checked | Leave out: one moderator (income) keeps the follow-ups simple |
| Monthly fuel sales by county | Only yearly county figures found | Leave out |
| YouBike trips | Taipei YouBike 2.0 rental records exist, but 2.0 replaced 1.0 only in December 2022, Taipei is all July county, and TPASS in the north bundles YouBike benefits | Leave out |
| Shared e-scooters | No open trip data found | Leave out |
| Intercity buses by route | No route-level open data found | Leave out |
| Freeway traffic | Freeway Bureau archive starts in June 2021 | Leave out: no 2017–2019 |
| Road crashes | Case-level files exist | Leave out as an outcome: the June 30, 2023 penalty reform hit the same weeks |

## Changes after November 16, 2026

One note: while testing the new bootstrap code on the spec v1 data (2019 only), we saw one weighted estimate, +1.3%, with test weights (mean entries over all days). It came after this plan was written, and nothing in the plan changed because of it.

- December 2, 2026: H2 (Taipei MRT corridor) dropped from the report and the code. The main estimate shows no clear rise in TRA trips to trace, and H2 used a different comparison (2019 only, station pairs inside Taipei). Its spec v1 result (+0.5%, placebo p = 0.82) stays in the project log.
- December 2, 2026: air quality, listed under "Not in this analysis" in November, returns as question 4, because the course instructor asked for outcomes tied to the SDG targets.
- December 2, 2026: after the MRT download script was removed, the scripts were renumbered (`03_build_panel.R`, `04_analysis.R`, `05_figures.R`). 32 R packages were updated to the versions in the Posit Package Manager snapshot of December 1, 2026, so that `renv::restore()` works without compilers on Windows. The estimates did not change (checked by rerunning the analysis).
- December 2, 2026: a rerun from scratch showed that Open-Meteo changed its rain data for 2019 and 2023 after our October download, because the request does not name a weather model. The estimates moved by at most 0.1 percentage point. The weather request will name a model in spec v3, and all four years will be downloaded again together.
