# AI-Assisted Economic Data Analysis: R implementation
# Install once if needed: install.packages(c("readr", "dplyr", "lubridate", "ggplot2", "tidyr"))

library(readr)
library(dplyr)
library(lubridate)
library(ggplot2)
library(tidyr)

out_dir <- "outputs"
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

fred_download <- function(series_id) {
  url <- paste0("https://fred.stlouisfed.org/graph/fredgraph.csv?id=", series_id)
  dat <- read_csv(url, show_col_types = FALSE)
  names(dat) <- c("date", "value")
  dat %>%
    mutate(date = as.Date(date), value = suppressWarnings(as.numeric(value))) %>%
    filter(!is.na(value))
}

gdp <- fred_download("GDPC1") %>%
  mutate(quarter = ceiling_date(date, "quarter") - days(1)) %>%
  group_by(quarter) %>%
  summarise(real_gdp = last(value), .groups = "drop")

cpi <- fred_download("CPIAUCSL") %>%
  mutate(quarter = ceiling_date(date, "quarter") - days(1)) %>%
  group_by(quarter) %>%
  summarise(cpi = mean(value), .groups = "drop")

unemployment <- fred_download("UNRATE") %>%
  mutate(quarter = ceiling_date(date, "quarter") - days(1)) %>%
  group_by(quarter) %>%
  summarise(unemployment_rate = mean(value), .groups = "drop")

fedfunds <- fred_download("FEDFUNDS") %>%
  mutate(quarter = ceiling_date(date, "quarter") - days(1)) %>%
  group_by(quarter) %>%
  summarise(fed_funds_rate = mean(value), .groups = "drop")

data <- gdp %>%
  left_join(cpi, by = "quarter") %>%
  left_join(unemployment, by = "quarter") %>%
  left_join(fedfunds, by = "quarter") %>%
  arrange(quarter) %>%
  filter(quarter >= as.Date("2000-01-01")) %>%
  mutate(
    gdp_growth_pct = (real_gdp / lag(real_gdp) - 1) * 100,
    inflation_annualized_pct = (cpi / lag(cpi) - 1) * 400
  ) %>%
  drop_na()

write_csv(data, file.path(out_dir, "economic_indicators.csv"))

variables <- data %>%
  select(gdp_growth_pct, inflation_annualized_pct,
         unemployment_rate, fed_funds_rate)
write_csv(
  as.data.frame(t(sapply(variables, summary))),
  file.path(out_dir, "descriptive_statistics.csv")
)
write.csv(cor(variables), file.path(out_dir, "correlation_matrix.csv"))

p1 <- data %>%
  select(quarter, gdp_growth_pct, inflation_annualized_pct) %>%
  pivot_longer(-quarter, names_to = "indicator", values_to = "percent") %>%
  ggplot(aes(quarter, percent, colour = indicator)) +
  geom_line() +
  geom_hline(yintercept = 0, linewidth = 0.3) +
  labs(title = "US GDP Growth and CPI Inflation",
       x = "Quarter", y = "Percent", colour = "Indicator") +
  theme_minimal()
ggsave(file.path(out_dir, "gdp_inflation.png"), p1, width = 10, height = 5)

p2 <- data %>%
  select(quarter, unemployment_rate, fed_funds_rate) %>%
  pivot_longer(-quarter, names_to = "indicator", values_to = "percent") %>%
  ggplot(aes(quarter, percent, colour = indicator)) +
  geom_line() +
  labs(title = "US Unemployment and Federal Funds Rate",
       x = "Quarter", y = "Percent", colour = "Indicator") +
  theme_minimal()
ggsave(file.path(out_dir, "unemployment_interest_rate.png"), p2,
       width = 10, height = 5)

message("Analysis complete. Outputs saved in: ", out_dir)
