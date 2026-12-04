# Analysis plan

Written on November 16, 2026, before the final run of `R/05_analysis.R` (now `R/04_analysis.R`; spec v2). Spec v3, for the follow-up questions and the new weather data, was added on December 3, 2026, before any of its runs. Any change after these dates goes in the last section, with the reason.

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
| Less air pollution and carbon | 11.6 (air quality in cities; indicator 11.6.2, PM2.5), 3.9, 13.2 | NO2 and PM2.5 at monitors; CO2 at the upper limit | A range if the air-quality gate passes, otherwise a calculation (question 4, spec v3 section 6); CO2 is a calculation |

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

## Spec v3 (December 3, 2026; revised December 4 after independent review)

Written before any run of the analyses below, except the change of inference in section 1, which was applied to the spec v2 results on December 4 (see "Changes"). The December 3 draft was read by four independent reviewers: an adversarial methodologist, a statistician, and two literature researchers (methods; transport and air quality). Their reports and the team's decisions are in the project log; each change below names its source. Every source named here is in `references.bib`, which an independent reference audit checked on December 4 (details, and that each source says what it is cited for). Everything in spec v2 stays as written unless this section changes it.

The TRA data were analysed before this plan (spec v1, spec v2, Milestones 3 and 4), so it is not a blind pre-analysis plan (Burlig 2018). Its purpose is to fix the follow-up choices before their runs and to make every change after that visible.

### 1. Estimates and inference (applied December 4 to the spec v2 results)

- Three estimates. The headline stays the one chosen in spec v2, renamed for what it is: the change with stations weighted by their May–June 2017–2019 entries ("weighted by station size"). It is a weighted average of station-level percentage changes, not the change in total entries. The change in total entries comes from a Poisson regression on entries with the same fixed effects and controls (Santos Silva and Tenreyro 2006). The change at a typical station (unweighted) stays. The team chose to keep the pre-registered headline and rename it, rather than promote the Poisson estimate after seeing it (December 4).
- Intervals. The 95% interval inverts the same restricted wild cluster bootstrap test (WCR) that gives the p-value, so the two always agree (MacKinnon, Nielsen and Webb 2023; Roodman et al. 2019). The unrestricted percentile-t interval of spec v2 is dropped: in the South-region check its interval excluded zero while p = 0.060.
- Smallest detectable effect: the true effect at which the 5% WCR test rejects in 80% of bootstrap samples, computed by shifting the no-effect bootstrap draws. It is about (bootstrap critical value + 0.84) × SE (Bloom 1995). It replaces 2.8 × (interval width / 3.92), which assumes a symmetric normal interval.
- Poisson inference: a jackknife by county (CV3) with t critical values on 18 degrees of freedom (MacKinnon, Nielsen and Webb 2023). A score bootstrap would match the WCR test more closely; the jackknife is the simpler choice and is reported as such.
- Appendix: the leave-one-county-out estimates and the CV3 interval for the headline. The statistician found that the effective number of counties is about 5–10 (the east-coast later counties carry much of the variance), so the reader should see that no single county decides the sign.

### 2. Weather, downloaded again for all four years

- Rain, gusts and daily maximum temperature all come from ERA5 (Open-Meteo, `models=era5`, about 25 km), one fixed model version for every year (Hersbach et al. 2020). The December 3 draft used ECMWF IFS for rain and gusts. Open-Meteo builds that archive with the most recent IFS version, ECMWF upgraded IFS (cycle 48r1) on June 27, 2023, four days before TPASS, and Open-Meteo recommends ERA5 when a series must stay consistent over decades. We infer that a model change at the treatment date could shift the rain and gust series between the before and after windows; ERA5 avoids that risk. ERA5's 25 km grid smooths local rain and heat. Since weather is a control, this changes only how much day-to-day variation it absorbs (on the limits of gridded weather data in economics, see Auffhammer et al. 2013).
- The download writes a new file (`weather_daily_era5.csv`), so no old rain is reused, and covers the 0.1-degree cells of the TRA stations and of the air-quality monitors.
- Bins, written here because spec v2 left them in the code: rain below 10, 10–40, 40–80, 80–200 and 200 mm or more; gusts below 60, 60–90 and 90 km/h or more; maximum temperature below 30, 30–32, 32–34 and 34 °C or more.
- The main model is run again with this weather. The paper reports these numbers; Milestone 4 keeps the old weather. If the headline moves by more than 0.5 percentage points, the paper says so and gives both.

### 3. New checks for question 1

- Check 15, heat: the main model with the temperature bins. Expected change: none. Published heat effects on ridership are small (in Austin, boardings at stops without shade fell 1.7% on the hottest days; Lanza and Durand 2021), and the date fixed effects absorb island-wide heat.
- Check 16, placebo years: each of 2017, 2018 and 2019 in turn treated as the TPASS year, against the other two. Their spread shows how much a whole group's summer can move in a year without TPASS, which county clustering cannot see (Bertrand, Duflo and Mullainathan 2004).
- Check 17, fake start: the same triple difference with March–April as "before" and May–June as "after", 2023 minus 2017–2019. The methodologist found the July/later gap rising through spring 2023; this shows whether +1.4% continues a rise that began before TPASS.
- Check 11 gets a second distance: without stations within 20 km of the other group, next to the 10 km version (the 10 km cutoff has no source; Butts 2023).
- Check 13, event study, changed: two-week bins (weeks −8 to −1 in four bins; weeks 0–12 in six bins, the last of three weeks), with the bin of weeks −8 and −7 as the reference, and standard errors clustered by county (9 coefficients, below the rank limit of 18). In spec v2, week −1 was the reference, but in 2023 that week lost its weekend to the Dragon Boat long weekend, which made every other week look low; and station clustering is finer than the level at which treatment is assigned (MacKinnon, Nielsen and Webb 2023; Abadie et al. 2023). The joint pre-test and HonestDiD use the county-clustered covariance; the paper reports the pre-test's power and the largest smoothness bound M at which the interval still excludes zero, if any (Roth 2022; Rambachan and Roth 2023).
- Check 14 (savings dose) is reported as descriptive: with July-county stations only, the slope is causal only under "strong parallel trends" (Callaway, Goodman-Bacon and Sant'Anna 2026). Its window ends December 22, and the October 2023 changes in Taoyuan, Miaoli and Keelung fall inside it.

### 4. Question 2: what an effect of this size means

Calculations with no new tests (`R/06_significance.R`, writing `output/tables/significance.csv`). Each input has its own column and source. The sums of trips use the change in total entries (Poisson) and its upper limit.

1. Added entries per day: B × e / (100 + e), where B is the mean daily entries at July-county sample stations in July–September 2023 and e the effect in percent. At the estimate and the upper limit, per day and over the 92 days. Then scaled to all July-county stations, assuming the same percent effect at the 13 newer stations left out of the sample.
2. Share of pass trips that would have been made anyway: 1 − [u / (100 + u)] / s, with u the upper limit and s = 25.28%, the TRA pass share in September 2023, the only month in the window that IOT reports (Table 6.1, p. 179). It is a national share; the July counties' share is probably higher, which makes the result conservative. The 2024 shares (28.5–29.5%) are outside the window and not used.
3. Public spending per added TRA trip, at the largest effect the data allow: the TRA fare gap paid in the July counties in July–September 2023 (IOT Table 6.69, p. 254, by pass scheme, if it gives it; otherwise the annual NT$7.13 billion, p. 274, scaled by July–September pass sales in Table 1.1, p. 21, and TRA's share), divided by the added trips at the upper limit scaled to all July-county stations. Every assumption gets a column and a range.
4. The official figure, compared like for like: first reproduce IOT's own comparison from the open data (TRA entries in March and June 2024 against the same months of 2023, all stations; IOT Table 6.21, p. 202, reports +15.4% and +12.7%), then show the causal upper limit for July–September 2023 beside it, with the differences in window and scope stated. We do not compute a share of the official figure that "TPASS explains", because the periods differ.
5. What published fare elasticities predict: (1 − c)^ε − 1 for pass trips, with c the price cut and short-run elasticities of −0.29 to −0.50 (metro and suburban rail; Paulley et al. 2006), times the pass share s. IOT describes TPASS prices as 30–50% of regular fares ("3~5 折", p. 271), a cut of 50–70% for a commuter paying single fares; commuters who already held TRA's own monthly tickets got a smaller cut, so this range leans high. Constant elasticities are a rough guide for cuts this large; the result is a benchmark, not a test.
6. CO2 at the upper limit: added trips over the 92 days × the average TRA trip (46.8 km in 2019: passenger-km over passengers, data.gov.tw #45069 and #30529; 27.6 km for local trains as a second line) × 128.51 g/km, IOT's factor for a car on city roads (p. 250). This assumes every added trip replaced a car trip of the full length with one person in the car, so it is an upper bound for TRA-added trips. The survey shares in the December 3 draft (18.22% and 16.52%, p. 418) are shares of pass members who drove or rode less by any amount, not shares of trips, so that line is dropped. IOT reports three CO2 figures for all of TPASS: 15,321 t a month (pp. 216–217, 430), 7,406 t a month (p. 274) and NT$103.3 million a year (Table 6.66, p. 251), which at NT$300 a tonne is about 28,700 t a month. All three are cited. NT$300 a tonne is Taiwan's carbon fee (p. 250), not a social cost of carbon, and is named as such.
7. One figure: the reproduced official comparison, the elasticity range and the causal upper limit side by side.

### 5. Question 3: who benefits

`R/07_income.R`.

- Data: median income per tax unit in the station's township, tax year 2022, filed in May 2023, before TPASS (Fiscal Information Agency, data.gov.tw #103066, file `111_165-9.csv`). Townships are matched on county and township name together, because names such as 中正區, 東區 and 大同 repeat across counties; we report the match rate and every ambiguous case. The measure describes the station's area, not the riders: many entries at hub stations are by people from elsewhere.
- Test: the change with a continuous income term, within county. The model adds county-by-date fixed effects and the terms after × z, after × z × 2023, D × z and D2023 × z, where z is standardized log income. θ, the coefficient on D2023 × z, is how the TPASS effect changes per standard deviation of income: the income gradient of the 2023 summer change in the July counties, minus the same gradient in the later counties. It compares stations within the same county on the same day, so it does not re-estimate the North–South difference (pass sales in the north were about 50 times those of the southern pass; IOT Table 1.1). A continuous term keeps the information a median split throws away (Royston, Altman and Sauerbrei 2006), and the statistician found the within-county version cuts the standard error by about half. Typical-station estimate (every station counts the same), so a few large hub stations do not decide it; the weighted version is in the appendix. Wild cluster bootstrap by county, WCR test and interval, 9,999 draws.
- Precision first: before the run, the smallest detectable θ from the three placebo years (2017–2019 only). If it is above 5 percentage points per standard deviation, the test is not run and question 3 is descriptive only. A gradient that large would be bigger than the largest average effect the data allow (about +5%).
- Expected direction: none. Lower-income riders may respond more to a lower price (free fares nearly doubled transit use among low-income adults in King County; Brough, Freedman and Phillips 2023), but the pass is worth more to long-distance commuters into the hubs.
- Who gets the money (descriptive, and labelled so): for July-county sample stations by income tercile, the share of stations, the share of entries in May–June 2017–2019, and the monthly saving for a daily commuter to the hub against single fares (`savings` in `stations.csv`; holders of TRA's own monthly tickets saved less). If TPASS mostly lowered fares for people who already rode, the money follows the existing entries.

### 6. Question 4: air quality

`R/08_air_quality.R`.

- Data: hourly NO2 and PM2.5 at the Ministry of Environment monitors (data.gov.tw #151824), May 1 to September 30 of 2017, 2018, 2019 and 2023; monitors matched by name to the current monitor list (API `aqx_p_07`), because rows before 2019 have no monitor ID.
- Monitors: general monitors only, in the 19 counties with TRA stations (traffic monitors are all in July counties and two later-county monitors are industrial, next to Mailiao). Kaohsiung is left out (its city pass started April 27, 2023, so its May–June is not a clean "before" for TPASS as a whole), and so is Yilan (a bus-only TPASS from August 28, 2023, inside the window). Before the gate, we report each county's share of the design's leverage, which needs no pollutant data.
- Daily means: at least 18 valid hours, the US EPA rule (40 CFR Part 50, Appendix N); Taiwan's own statistics use 16, which is a check. Hours coded "ND" (below the detection limit; the smallest reported PM2.5 value is 2 µg/m³) are set to 1 µg/m³, half the detection limit, and count as valid hours, as EPA guidance advises when fewer than 15% of values are non-detects (EPA QA/G-9S, 2006); ND = 0 and ND = 2 are checks, and monitors with more than 15% ND hours leave the PM2.5 sample. Negative hourly values are kept, as the same guidance asks. NO2 has no ND hours. A monitor enters if it has a valid daily mean on at least 90% of the days in each year's window, for each pollutant separately; the counts by group are reported before the gate.
- Model: log(daily mean) = β D + δ D2023 + rain, gust and temperature bins at the monitor's cell + monitor-by-year fixed effects + date fixed effects. Every monitor counts the same. WCR bootstrap by county with test-inversion intervals, 9,999 draws. 100 × (exp(δ) − 1) is the change in the typical daily level at a typical monitor, not in the mean concentration that SDG indicator 11.6.2 uses; levels (ppb and µg/m³) are in the appendix. Check: air-quality-zone-by-date fixed effects, because pollution episodes cross county lines.
- Gate, run before any 2023 air data are downloaded: for each of 2017, 2018 and 2019 treated as a fake TPASS year against the other two, the smallest detectable effect from section 1 and the placebo estimate itself. The gate statistic is the largest, over the three fake years, of the larger of the two. NO2 passes if it is 5% or less; PM2.5 is gated on its own number. Five percent lies inside the range of published pollution effects of fare policies, none of which is a monitor NO2 concentration: road CO2 from emission inventories fell 5.9% after Luxembourg made public transport free (Eibinger and Fernando 2026), and a pollution index fell by more than 8% under Germany's 9-Euro-Ticket (Gohl and Schrauth 2024), which cut car traffic by 1–5% (Liebensteiner et al. 2026). TPASS was a smaller price change than either, so the 5% line is a judgement, generous to the design. The statistician's run of this gate on the TRA data found the real 2023 design up to a third less precise than the placebo years, which the paper will say.
- If a pollutant passes, its 2023 result is reported whatever its width. If it fails, it is not run, and the paper reports the smallest detectable effect as what the monitors can and cannot show, next to the CO2 calculation.
- How to read δ: the effect of TPASS as a whole in the July counties, plus anything else in 2023 that changed summer air in those counties only; pollution drifting across county lines pulls it toward zero. Even a passed gate cannot detect the effect IOT's own figures imply: 12,711 t of car CO2 and 2,610 t of scooter CO2 a month (p. 430) at the p. 250 factors are about 99 million car-km and 30 million scooter-km a month, a small part of road traffic. The air result is a range, not evidence that TPASS did or did not clean the air, and the SDG table says "range if the gate passes; otherwise a calculation".

### 7. Number of tests

- Confirmatory: one, the headline (weighted by station size, main model).
- Checks 1–17 re-estimate the same number. We read them as a set (their range and how many have p < 0.05), with no correction.
- Follow-up tests: at most three (θ for income; NO2 and PM2.5 if they pass the gate). We report each p-value and the Holm-adjusted one (Holm 1979).
- The regional estimates (North, Central, South) are exploratory: no test of a regional difference is run, and the paper does not present one as a finding.
- The calculations in question 2 and the descriptive tables have no tests.

### 8. Order of work

1. Record the date and SHA-256 hash of this file in the project log.
2. Done December 4: the inference in section 1 applied to the spec v2 results (old weather), for Milestone 4.
3. Download the ERA5 weather for all four years at the station and monitor cells.
4. Without any 2023 air data: the monitor sample and leverage, the air-quality gate, and the income MDE. Their results go in the log before anything else runs.
5. Download 2023 air data only for pollutants that pass.
6. Runs: the main model with the new weather, checks 11 (20 km), 13 (revised), 15–17, and questions 2–4.

## Changes after November 16, 2026

One note: while testing the new bootstrap code on the spec v1 data (2019 only), we saw one weighted estimate, +1.3%, with test weights (mean entries over all days). It came after this plan was written, and nothing in the plan changed because of it.

- December 2, 2026: H2 (Taipei MRT corridor) dropped from the report and the code. The main estimate shows no clear rise in TRA trips to trace, and H2 used a different comparison (2019 only, station pairs inside Taipei). Its spec v1 result (+0.5%, placebo p = 0.82) stays in the project log.
- December 2, 2026: air quality, listed under "Not in this analysis" in November, returns as question 4, because the course instructor asked for outcomes tied to the SDG targets.
- December 2, 2026: after the MRT download script was removed, the scripts were renumbered (`03_build_panel.R`, `04_analysis.R`, `05_figures.R`). 32 R packages were updated to the versions in the Posit Package Manager snapshot of December 1, 2026, so that `renv::restore()` works without compilers on Windows. The estimates did not change (checked by rerunning the analysis).
- December 2, 2026: a rerun from scratch showed that Open-Meteo changed its rain data for 2019 and 2023 after our October download, because the request does not name a weather model. The estimates moved by at most 0.1 percentage point. The weather request will name a model in spec v3, and all four years will be downloaded again together.
- December 3, 2026: spec v3 added (the section above), before any of its runs.
- December 4, 2026: spec v3 revised after four independent reviews (methodologist, statistician, methods literature, transport and air-quality literature), before any of its runs. The changes and their reasons are in the spec v3 section; the main ones: ERA5 for all weather (IFS was upgraded on June 27, 2023), a continuous within-county income test in place of the median split, an air-quality gate of 5% that also counts the placebo estimates, general monitors only without Kaohsiung and Yilan, ND hours set to 1 µg/m³, and the survey-share CO2 line dropped.
- December 4, 2026: inference changed for every bootstrap estimate, including the spec v2 results. The 95% interval now inverts the restricted bootstrap test that gives the p-value, because the two came from different procedures and could disagree (South-region check: interval −4.1% to −0.2% with p = 0.060). The change widens the headline interval (upper end +4.2% to about +4.8%), so it was not chosen for a better-looking result. The smallest detectable effect is now computed from the same bootstrap at 80% power. The headline keeps its spec v2 definition but is renamed "weighted by station size", because it is a weighted average of station changes; the change in total entries is now the Poisson estimate (jackknife by county, t with 18 df), formerly check 3. The share of pass trips that would have been made anyway uses the September 2023 pass share (25%) and the Poisson upper limit; the 30% share was from 2024. The team approved these four changes on December 4. Results before the change are archived in `Final Project/archive/spec_v2_before_wcr_2026-12-04/`.
