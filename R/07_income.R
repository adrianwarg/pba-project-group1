# Who benefits: could the comparison detect an effect that differs with township income, and who
# gets the money.
#
# Source: Fiscal Information Agency, income per tax unit by village and township (data.gov.tw #103066),
#   tax year 2022 (民國 111, filed in May 2023, before TPASS). The rows named 合計 are township totals.
# Needs: data-raw/tra/tra_stations.json (01), data/stations.csv and data/station_day.csv.gz (03).
# Output:
#   data/income/station_income.csv   township and median income of each station
#   output/tables/income_gate.csv     smallest detectable income gradient in the years without TPASS
#   output/tables/income_terciles.csv who gets the money: July-county stations by township income
#   output/tables/savings_monthly_ticket.csv  the commuter's saving against single tickets and TRA's monthly ticket
# The test on 2023 was to run only if the gate in section 3 passed. It failed, so this part is
# descriptive only.

source("R/00_setup.R")
source("R/wild_boot.R")
set.seed(20230701)
base_years <- c(2017, 2018, 2019)

# 1. Income of each station's township ------------------------------------------------------------
f <- download_logged("https://www.fia.gov.tw/WEB/fia/ias/ias111/111_165-9.csv",
                     file.path(paths$raw, "income", "fia_income_111.csv"),
                     "data.gov.tw #103066: FIA income per tax unit by village and township, tax year 2022")
townships <- read_csv(f, col_types = cols(.default = "c")) |>
  set_names(c("township", "village", "units", "total", "mean", "median", "q1", "q3", "sd", "cv")) |>
  filter(village == "合計") |>
  transmute(township, tax_units = as.numeric(units), median_k = as.numeric(median), mean_k = as.numeric(mean))

# The township is the start of the station's address (county and township together, so that
# names such as 中正區 or 東區, which repeat across counties, are told apart)
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
address <- fromJSON(file.path(paths$raw, "tra", "tra_stations.json")) |>
  as_tibble() |>
  transmute(code = stationCode, address = stationAddrTw |> str_remove_all("[[:space:]]") |> str_replace_all("台", "臺"))
matches <- address |>
  cross_join(townships |> select(township)) |>
  filter(str_starts(address, fixed(township))) |>
  group_by(code) |>
  summarise(n_match = n(), township = township[which.max(nchar(township))], .groups = "drop")
station_income <- stations |>
  filter(balanced) |>
  select(code, name_en, county, cohort) |>
  left_join(address, by = "code") |>
  left_join(matches, by = "code") |>
  left_join(townships, by = "township") |>
  mutate(z = (log(median_k) - mean(log(median_k), na.rm = TRUE)) / sd(log(median_k), na.rm = TRUE))
dir.create(file.path(paths$data, "income"), showWarnings = FALSE)
write_excel_csv(station_income, file.path(paths$data, "income", "station_income.csv"))
cat("Sample stations:", nrow(station_income), "| matched to one township:", sum(station_income$n_match == 1, na.rm = TRUE),
    "| more than one:", sum(station_income$n_match > 1, na.rm = TRUE), "| none:", sum(is.na(station_income$n_match)), "\n")
print(station_income |> filter(is.na(n_match) | n_match > 1) |> select(code, name_en, address, township, n_match))
cat("Townships:", n_distinct(station_income$township), "| median income (NT$1,000 per tax unit): ",
    paste(round(quantile(station_income$median_k, c(0, .25, .5, .75, 1), na.rm = TRUE)), collapse = " / "), "\n")

# 2. Data for the income model -------------------------------------------------------------------------
# Typical-station estimate (every station counts the same), with county-by-date fixed effects, so
# stations are compared with others in the same county on the same day. z is standardized log
# median income across the sample stations.
ps <- read_csv(file.path(paths$data, "station_day.csv.gz"),
               col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                long_weekend = "l", .default = "d")) |>
  filter(!is.na(entries), year(date) %in% c(base_years, 2023), month(date) %in% 5:9) |>
  inner_join(station_income |> select(code, county, cohort, z), by = "code") |>
  mutate(year = year(date), y = log(entries + 1), july = cohort == "Wave 1",
         after = as.integer(month(date) >= 7), D = as.integer(july) * after,
         rain_bin = rain_bins(rain_era5), gust_bin = gust_bins(gust_era5),
         code_yr = paste(code, year), county_date = paste(county, date))

# Terms for "the TPASS year" ty: after x z, after x z x ty, D x z and D x ty x z. The coefficient on
# the last, theta, is how the July counties' change in ty differs per standard deviation of income,
# minus the same gradient in the later counties.
income_terms <- \(d, ty) d |>
  mutate(Fy = as.integer(year == ty), after_z = after * z, after_z_ty = after * z * Fy,
         D_z = D * z, D_ty_z = D * Fy * z)
income_rhs <- c("after_z", "after_z_ty", "D_z", "D_ty_z", "rain_bin", "gust_bin")

# 3. Gate: the smallest detectable theta in the years without TPASS -----------------------------------
# Each of 2017, 2018 and 2019 in turn as the TPASS year, against the other two. The test on 2023
# runs only if the largest of the three is 5 percentage points per standard deviation or less.
gate <- map_dfr(base_years, \(ty) {
  d <- ps |> filter(year %in% base_years) |> income_terms(ty)
  wb <- wild_boot_any(d, "y", income_rhs, "D_ty_z", c("code_yr", "county_date"), "county", B = 9999)
  tibble(placebo_year = ty, estimate_pct = pct(wb$b), lo_pct = pct(wb$lo), hi_pct = pct(wb$hi), p = wb$p,
         mde_pct = pct(wb$mde), se = wb$se, n_obs = wb$n, counties = wb$G)
})
gate <- gate |> mutate(gate_mde_pct = max(mde_pct), passes = max(mde_pct) <= 5)
write_csv(gate, file.path(paths$tab, "income_gate.csv"))
print(gate, width = Inf)
cat("Income gate: largest smallest-detectable gradient", round(max(gate$mde_pct), 2),
    "pp per SD ->", if (gate$passes[1]) "passes: the 2023 test runs" else "fails: question 3 is descriptive only", "\n")

# 4. Who gets the money (descriptive) ---------------------------------------------
# July-county sample stations by township income third: their share of the stations and of the
# entries before TPASS (May-June 2017-2019), and the monthly saving of a daily commuter to the
# regional hub (03_build_panel.R). Stations in the same township stay in the same third.
before <- ps |>
  filter(year %in% base_years, month(date) %in% 5:6) |>
  group_by(code) |>
  summarise(entries_before = mean(entries))
terciles <- station_income |>
  filter(cohort == "Wave 1") |>
  left_join(stations |> select(code, savings, region, fare_2023, pass_price), by = "code") |>
  mutate(savings_monthly = pmax(0, 0.85 * 21 * 2 * fare_2023 - pass_price)) |>   # against TRA's monthly ticket (section 5)
  left_join(before, by = "code") |>
  mutate(tercile = cut(median_k, quantile(median_k, c(0, 1/3, 2/3, 1)), include.lowest = TRUE,
                       labels = c("Lowest third", "Middle third", "Highest third"))) |>
  group_by(tercile) |>
  summarise(stations = n(), townships = n_distinct(township),
            income_range_k = paste(min(median_k), "-", max(median_k)),
            entries_before = sum(entries_before),
            mean_saving_ntd = mean(savings), median_saving_ntd = median(savings),
            mean_saving_monthly_ntd = mean(savings_monthly),
            north = sum(region == "North"), central = sum(region == "Central"), south = sum(region == "South")) |>
  mutate(share_stations = 100 * stations / sum(stations), share_entries = 100 * entries_before / sum(entries_before))
write_csv(terciles, file.path(paths$tab, "income_terciles.csv"))
print(terciles, width = Inf)

# 5. Savings against TRA's own monthly ticket ---------------------------------------------------------
# Before TPASS, TRA sold a 30-day commuter ticket priced at 21 days of return fares less 15% (Public
# Television Service, December 31, 2014). For the same daily commuter to the hub, the saving with the
# pass against that ticket, set to zero where the pass costs more, as for single tickets.
july_st <- stations |>
  filter(balanced, cohort == "Wave 1") |>
  mutate(monthly_ticket = 0.85 * 21 * 2 * fare_2023, savings_monthly = pmax(0, monthly_ticket - pass_price))
savings_cmp <- tibble(compared_with = c("44 single tickets", "TRA's 30-day ticket"),
                      mean_saving_ntd = c(mean(july_st$savings), mean(july_st$savings_monthly)),
                      stations_with_saving = c(sum(july_st$savings > 0), sum(july_st$savings_monthly > 0)),
                      stations = nrow(july_st))
write_csv(savings_cmp, file.path(paths$tab, "savings_monthly_ticket.csv"))
print(savings_cmp)
