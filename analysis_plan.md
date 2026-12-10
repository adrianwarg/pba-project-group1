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

## Spec v4 (December 7, 2026)

Written after the spec v3 runs and the literature phase (`Final Project/Literature_Review.md`), before any run below. The team chose the drops and the new analyses on December 7 (`Final Project/Analysis_Proposals_2026-12-07.md`). The aim of the new analyses is what TPASS did to behaviour and to outcomes beyond TRA: car and scooter use, road safety, where people buy homes, and leisure against commuting. Everything in spec v2 and v3 stays unless this section changes it.

### 1. Dropped

The savings dose (check 14), the North, Central and South splits, the HonestDiD smoothness bounds, the storm-day check (check 12) and the money per added trip at a full single fare (question 2, item 3; the pass trips per added trip stay). Reasons are in the proposal; the spec v3 results stay in `Final Project/archive/` and in the log. Their code leaves the scripts.

Each bootstrap run gets its own seed, derived from its label, so that adding or dropping a run no longer changes the draws of the others. This changes the draws, and so the last digits of p-values and intervals, of every check once; the main estimates keep the seed they have.

### 2. Synthetic difference-in-differences on the spring 2023 path (check 18)

Question: is the July counties' summer gain larger than their spring 2023 path predicts? Check 17 found them gaining 1.6% on the later counties from March–April to May–June 2023.

- Panel: the 19 counties by week (Monday to Sunday), counted from the Monday nearest March 6 of each year, 30 weeks. Outcome: log of the week's total entries at the county's sample stations in 2023, minus the mean of the same week in 2017, 2018 and 2019.
- Pre-period: the weeks from March 6 to June 18, 2023. The weeks of June 19–25 (the 2023 Dragon Boat holiday) and June 26–July 2 (which holds July 1–2, the first TPASS days) are left out. Post-period: July 3 to October 1. Any week with a long weekend in any of the four years is left out of both periods (revised after the review: such weeks compare a holiday in one year with ordinary weeks in the others, and SDID's time weights tend to load on the last pre-weeks).
- Estimator: synthetic difference-in-differences (Arkhangelsky et al. 2021) with their regularized unit weights and time weights, solved in R with CVXR. The weights are solved with two solvers (OSQP and ECOS), which must agree to 1e-4. Reported next to plain difference-in-differences, synthetic control, and difference-in-differences with each group's linear trend over the pre-period carried into the post-period, which is the comparison that extends the spring trend.
- Estimand: the equal-weight average over the 11 July counties, not the station-size-weighted headline; with 8 donors the weights are coarse.
- Inference: the jackknife over counties (their Algorithm 3). Their placebo method needs more donors than treated units and is not used.
- Expected: below the triple difference if the spring rise continued into the summer. It is a check of the headline, not a new test.

### 3. Leisure against commuting (follow-up test 1)

Question: did TPASS change trips on days off more than on workdays? Days off (weekends and holidays, the calendar's `day_off`, which mixes the two) carry more leisure trips; workdays more commuting.

- Model: the main model (weighted by station size, ERA5 weather) with D and D2023 each interacted with day_off, and station-by-year-by-day-type fixed effects in place of station-by-year (revised after the review: without them, any 2023 change in the gap between July-county and later-county weekend entries would enter θ). y = β D + β' D × day_off + δ D2023 + θ D2023 × day_off + weather + station-by-year-by-day-type and date fixed effects. θ is the difference between the effect on days off and on workdays.
- Inference: WCR bootstrap by county for θ, test-inversion interval, 9,999 draws, two-sided.
- Known before the run: the spec v3 split-sample checks gave +1.4% on workdays and +2.7% on days off, so θ is expected near their difference. The test adds an interval for that difference.

### 4. Gasoline sales (follow-up test 2, gated)

Question: did TPASS cut car and scooter use in the July counties? IOT's CO2 figures imply about 99 million fewer car-km and 30 million fewer scooter-km a month (p. 430 with the p. 250 factors), about 1% of national gasoline sales, or about 1.4% if it all falls in the July counties.

- Data: monthly gasoline and diesel sold at filling stations by county, in kilolitres (Energy Administration, data.gov.tw #8849, one file per month from January 2015; source: CPC and Formosa Petrochemical). Before this section was written, the July 2019 and July 2023 files were opened to check the layout; no comparison was computed.
- Sample: the 17 counties with TRA stations except Kaohsiung (city pass from April 27, 2023, inside the before window) and Yilan (bus-only pass from August 28, inside the after window), as in question 4 (revised after the review). Checks: all 19 counties; without the east coast (Yilan, Hualien, Taitung).
- Model: county-month panel, May–September of 2017, 2018, 2019 and 2023. log(gasoline) = β D + δ D2023 + county-by-year and year-by-month fixed effects, where D is 1 for July counties in July–September. Weighted by each county's May–June 2017–2019 gasoline, so δ is a weighted average of the county changes in gasoline, with weights proportional to their sales (unweighted in the appendix). No weather controls (monthly totals).
- Inference: WCR bootstrap by county, 9,999 draws, two-sided.
- Gate, run before the 2023 model: with each of 2017, 2018 and 2019 as a fake TPASS year against the other two, the larger of the smallest detectable effect and the absolute placebo estimate, the largest over the three years. Gasoline is tested on 2023 only if this is 3% or less. A passed gate means effects of about 3% would be seen, not effects the size of IOT's implied 1–1.4%: power at 1% is about 15%. So the paper reports the interval as the result (the effects it rules out), with the power at 1% beside it. If the gate fails, the paper reports what the data can detect next to IOT's implied figure.
- Negative control: the same model on diesel, mostly freight. Reading rule, written before the run: diesel's smallest detectable effect is computed from the same placebo years; if the diesel interval excludes zero, or diesel's smallest detectable effect is larger than the gasoline estimate, the paper says the negative control cannot rule out a regional shock.
- Check against the spring trend: a fake start (May–June against March–April, 2023 minus 2017–2019), as check 17 does for TRA. Reported as a check, not as a gate.

### 5. Road crashes (descriptive, not a test)

Question: what happened to road crashes, one of TPASS's three official goals (IOT p. 257; SDG 3.6)? IOT counts 121 fewer crashes a month nationwide (p. 274), about 0.4% of casualty crashes.

- Data: the National Police Agency's casualty crash files (A1 and A2), one row per party (data.gov.tw #158862 and #158863 for 2018 and 2019, #167905 for 2023). A crash is the row for party 1. There is no 2017 file, so the years without TPASS are 2018 and 2019. Crashes recorded by the freeway police and other special units have no county and are left out.
- Why not a test (revised after the review, the team's decision of December 7): the traffic-penalty reform took effect on June 30, 2023, in every county; it raised fines for not yielding to pedestrians and the number of violations citizens may report, which bites hardest in the six special municipalities, all July counties. The estimate is therefore TPASS plus any difference in the reform's effect between the groups, and is reported with that label, its interval, and no Holm p-value.
- Model: county-day counts of casualty crashes, May–September of 2018, 2019 and 2023, the 17 counties of section 4 (all 19 as a check); Poisson regression with D and D2023 as in the main model, county-by-year and date fixed effects, daily rain and gust bins at the cell of the county's busiest sample station. Check: crashes involving a scooter. Inference: county jackknife (CV3), t with G − 1 degrees of freedom; smallest detectable effect (t at 0.975 + 0.84) × the CV3 standard error, from the placebo contrasts (2018 against 2019 for July–September against May–June, and for May–June against March–April).
- Check without the reform threat: the October rollout (Hsinchu City, Hsinchu County and Hualien against Yunlin, Chiayi City and Chiayi County; October–December against August–September 2023, minus 2018–2019), when the reform was in force in both windows. With 6 counties, inference is randomization inference over the 20 ways to choose 3 of them (smallest possible p = 0.05) next to the jackknife.

### 6. House prices near TRA stations (descriptive figure, not a test)

Revised after the review, the team's decision of December 7. A house price prices decades of access, and buyers in the later counties knew TPASS would reach them within three to six months, so a July/later contrast in July–September 2023 prices at most those months of earlier access. The amended Equalization of Land Rights Act (from July 1, 2023) and the youth mortgage scheme (新青安, from August 1, 2023) also start inside the window. So there is no estimate and no test.

- Figure: monthly hedonic-adjusted log price per square metre (building type, age, floor area and rooms) of dwelling sales in townships with a TRA station and townships without one, in the July counties and in the later counties, January 2022 to December 2024, with July 1 and August 1, 2023 marked. Data: actual-price registration (Ministry of the Interior), with the registration window and dwelling rules recorded in "Changes"; sales of buildings less than one year old are left out (first transfers of pre-sale units, priced years earlier). A station township has at least one TRA station open in 2017, from the full station list.

### 7. Number of tests and order of work

- Confirmatory: still one, the headline.
- Follow-up tests: at most two (θ for days off; gasoline if its gate passes), each with its two-sided p-value and the Holm-adjusted one. Diesel, the fuel and crash checks, the crash estimates, SDID and the housing figure are not tests.
- Seeds: each check's seed comes from its label, so labels are fixed before the runs and not reworded afterwards. The main estimates use the seed at the top of `04_analysis.R`, and their draws depend on the Milestone 4 rows running first.
- Order: (1) record the date and hash of this file; (2) drop the analyses in section 1 and reseed; (3) download fuel, crash and price data; (4) run the gasoline gate, without the 2023 model, and log it; (5) run everything else.

## Changes after November 16, 2026

One note: while testing the new bootstrap code on the spec v1 data (2019 only), we saw one weighted estimate, +1.3%, with test weights (mean entries over all days). It came after this plan was written, and nothing in the plan changed because of it.

- December 2, 2026: H2 (Taipei MRT corridor) dropped from the report and the code. The main estimate shows no clear rise in TRA trips to trace, and H2 used a different comparison (2019 only, station pairs inside Taipei). Its spec v1 result (+0.5%, placebo p = 0.82) stays in the project log.
- December 2, 2026: air quality, listed under "Not in this analysis" in November, returns as question 4, because the course instructor asked for outcomes tied to the SDG targets.
- December 2, 2026: after the MRT download script was removed, the scripts were renumbered (`03_build_panel.R`, `04_analysis.R`, `05_figures.R`). 32 R packages were updated to the versions in the Posit Package Manager snapshot of December 1, 2026, so that `renv::restore()` works without compilers on Windows. The estimates did not change (checked by rerunning the analysis).
- December 2, 2026: a rerun from scratch showed that Open-Meteo changed its rain data for 2019 and 2023 after our October download, because the request does not name a weather model. The estimates moved by at most 0.1 percentage point. The weather request will name a model in spec v3, and all four years will be downloaded again together.
- December 3, 2026: spec v3 added (the section above), before any of its runs.
- December 4, 2026: spec v3 revised after four independent reviews (methodologist, statistician, methods literature, transport and air-quality literature), before any of its runs. The changes and their reasons are in the spec v3 section; the main ones: ERA5 for all weather (IFS was upgraded on June 27, 2023), a continuous within-county income test in place of the median split, an air-quality gate of 5% that also counts the placebo estimates, general monitors only without Kaohsiung and Yilan, ND hours set to 1 µg/m³, and the survey-share CO2 line dropped.
- December 4, 2026: inference changed for every bootstrap estimate, including the spec v2 results. The 95% interval now inverts the restricted bootstrap test that gives the p-value, because the two came from different procedures and could disagree (South-region check: interval −4.1% to −0.2% with p = 0.060). The change widens the headline interval (upper end +4.2% to about +4.8%), so it was not chosen for a better-looking result. The smallest detectable effect is now computed from the same bootstrap at 80% power. The headline keeps its spec v2 definition but is renamed "weighted by station size", because it is a weighted average of station changes; the change in total entries is now the Poisson estimate (jackknife by county, t with 18 df), formerly check 3. The share of pass trips that would have been made anyway uses the September 2023 pass share (25%) and the Poisson upper limit; the 30% share was from 2024. The team approved these four changes on December 4. Results before the change are archived in `Final Project/archive/spec_v2_before_wcr_2026-12-04/`.
- December 7, 2026: details the spec v3 text left open, fixed before the step-4 runs (section 8) and before any gate result was seen. (1) Both gates treat each of 2017, 2018 and 2019 in turn as the TPASS year against the other two; the income gate uses the largest of the three smallest detectable gradients, as the air gate uses the largest of its three statistics. (2) Both gates are on the percent scale, 100 × (exp(x) − 1). (3) z is standardized across the 183 sample stations, each counted once. (4) The income model uses the ERA5 rain and gust bins, as the main model does (temperature only in check 15). (5) The PM2.5 ND share is taken over all valid hours of 2017–2019 together. (6) The 90% valid-day rule is applied to each of 2017, 2018 and 2019 for the gate, and to 2023 when it is downloaded; a monitor that fails it in 2023 leaves that pollutant's sample. (7) The leverage shares use the 2017–2019 days with a valid mean and assume every 2023 day is valid. (8) Daily means of zero or less cannot be logged and are left out; their number is reported. (9) The bootstrap is now one shared function (`R/wild_boot.R`), which gives the same numbers as the function in `04_analysis.R` to every printed digit (checked on the main estimates with 999 draws).
- December 7, 2026: step 4 of section 8 run. Both gates failed: the air-quality statistic is 19.3% for NO2 and 36.6% for PM2.5 (line 5%), and the smallest detectable income gradient reaches 9.0 percentage points per standard deviation (line 5). As section 6 and section 5 say, no 2023 air data are downloaded (step 5 is skipped), question 4 reports what the monitors can detect next to the CO2 calculation, and question 3 is descriptive only. With no follow-up tests left, the headline is the only test (section 7). Numbers and leverage shares are in `output/tables/air_gate.csv`, `air_leverage.csv` and `income_gate.csv`.
- December 7, 2026, before the step-6 runs: (1) Question 2, item 3 changed. IOT gives the fare gap by pass scheme for all modes together and per year (Table 6.69), and nowhere TRA's part of it, so the TRA fare gap for July–September 2023 cannot be computed as written. The item now reports the pass trips per added trip, s × (100 + e) / e, and the money only as a conditional calculation: what those trips' discounts cost if the gap per TRA pass trip were a full 2023 single fare (the average local-train trip, 27.6 km, and the average trip, 46.8 km). The true gap is smaller, because part of each pass price goes to TRA. A plausibility column gives that sum as a share of all TPASS spending in a quarter. (2) Check 17 needs weather for March and April, so ERA5 is downloaded for March–April of the four years as well. (3) The spec v2 weather results that Milestone 4 reports are run first in `04_analysis.R` and kept in `results.csv` as "Main, spec v2 weather (Milestone 4)"; the two tables Milestone 4 reads are kept as they were in `milestones/milestone4_tables/`. (4) Check 13: the average of weeks 0–12 weights each bin by its number of weeks (2, 2, 2, 2, 2, 3); the pre-test's power is the linear pre-trend (log points per two weeks) that the joint test detects with 50% and 80% probability (chi-square approximation, Roth 2022), with the bias that trend would put into the average; HonestDiD smoothness bounds at M = 0.1, 0.25, 0.5 and 1 percentage points per two weeks. (5) Check 12 uses the ERA5 gusts, with the same 88 km/h line. (6) The share of pass trips made anyway uses s = 25.28%, the figure written in section 4 (Milestone 4 used 25%). (7) Question 2's figures are typed in `data/source_figures.csv` with their pages; the figure of item 7 is `fig7_significance.png`.
- December 7, 2026: spec v4 added (section above), before any of its runs: the team dropped five analyses and chose a leisure-against-commuting test, gasoline sales with diesel as a negative control, road crashes and house prices near stations (each gated on its smallest detectable effect in years without TPASS), and synthetic difference-in-differences on the spring 2023 path. Bootstrap runs are now seeded by label.
- December 7, 2026, building the spec v4 data, before any gate or model: (1) Home sales are registered up to a year or more after the contract, so each contract year gets the same window of registration files, from its first quarter to the second quarter of the next year (for 2017: 106S1 to 107S2). (2) In the 2017 files about a third of dwellings record their use as 見其他登記事項 ("see other registration items") instead of 住家用, so requiring a residential use dropped them; dwellings are now kept unless the use is commercial, office, industrial, agricultural, storage or parking. Sales kept, January–September: 140,749 (2017), 141,024 (2018), 150,923 (2019), 123,547 (2023). Only counts by year, month and building type were looked at. (3) Crash counts were checked only as yearly totals (2018: 316,631; 2019: 337,834; 2023: 397,292 casualty crashes handled by county police).
- December 7, 2026, after an adversarial methodologist review of spec v4 (`Final Project/reviews/spec_v4_2026-12-07/methodologist.md`) and before any of its runs: the days-off model gets station-by-year-by-day-type fixed effects; SDID's pre-period ends on June 18, leaves out the Dragon Boat week and the week with July 1–2, and drops long-weekend weeks, with a solver check and a linear-trend comparison; gasoline and crashes leave out Kaohsiung and Yilan, as air quality does, with checks on all 19 counties and without the east coast, a spring fake start, and a reading rule for diesel; the team made crashes descriptive (the reform confounds them) and house prices a descriptive figure (prices capitalize long-run access, and two housing policies start in the window); at most two follow-up tests, two-sided. The pre-review text is kept in the same folder.
- December 8, 2026, before its run: a check of the pre-test in check 13, asked for by the second review of the paper draft and approved by the team the same day. In 2023 the joint test that the three two-week bins before July 1 are zero rejects (p = 0.033), and Wald tests clustered on 19 counties can reject more often than their nominal 5%. The same event study and the same joint test are run with each of 2017, 2018 and 2019 as the TPASS year against the other two years without TPASS, as the placebo years of check 16 do, with 2023 left out: the same bins, headline weights, ERA5 rain and gust bins, station-by-year and date fixed effects, long weekends left out, and standard errors clustered by county. The script first reruns the 2023 test and stops if it does not reproduce p = 0.033. Reported: each year's three pre-period bins, Wald F and p-value, and how many of the three years reject at 5% (`R/13_pretest_placebo.R`, `output/tables/event_study_pretest_placebo.csv`). Reading rule, written before the run: if two or three of the three years reject, the paper says the test often rejects in summers without TPASS, so the 2023 rejection is weak evidence of a pre-trend; if none rejects, the paper says the 2023 rejection is unusual among these summers and treats a pre-period difference as a real threat to the upper limit; if one rejects, the paper reports the count without a conclusion either way. With three years the check cannot estimate the test's false-rejection rate; it only shows whether rejections of this size occur without TPASS. It is a check, not a test, and changes no estimate.
- December 10, 2026, after the paper draft: the code no longer runs the analyses that the paper does not report. They remain in the git history (commit 9f9c42f). Removed:
  - the house-price index (spec v4 section 6) and its home-sales download
  - the table that steps from a before-after comparison to the triple difference
  - the power of the event-study pre-test
  - the air-quality leverage table and the monitor-sample counts
  - the synthetic control in check 18 (synthetic DiD, plain DiD and DiD with county trends stay)
  - the gasoline checks on all 19 counties and without the east coast
  - the casualty-crash estimates for the July counties, which the June 30, 2023 penalty reform confounds, and their placebo rows (the October rollout estimate stays)
  - the Holm-adjusted p-values

  The Milestone 4 estimate with the earlier weather data is now labelled "Main, earlier weather data (Milestone 4)". A full rerun of `run_all.R` reproduced every remaining table exactly, so no estimate changed.
