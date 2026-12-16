# Plots from the catch tables

Once the catch is in the right shape, a plot takes a few lines of
[dplyr](https://dplyr.tidyverse.org) and
[ggplot2](https://ggplot2.tidyverse.org). The raising, the length units
and the zeros are already dealt with in `HL_length` and `HL_summary`, so
the code below is about the question, not the data format.

All examples use the first-quarter North Sea survey (NS-IBTS) with the
GOV trawl, valid hauls only, since 1991. Most use haddock.

``` r

library(obus)
library(dplyr)
library(ggplot2)

hauls <- dr_con("HH") |>
  filter(Survey == "NS-IBTS", Quarter == 1, Gear == "GOV",
         HaulValidity == "V", Year >= 1991)
```

`hauls` is not loaded into R yet. It is a query, and each example below
fetches only the rows it needs.

## Abundance and biomass over time

[`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
gives one row per haul for the species you name. A haul that did not
catch it gets a zero.
[`stat_summary()`](https://ggplot2.tidyverse.org/reference/stat_summary.html)
then takes the mean over hauls in each year, with a bootstrap interval.

``` r

catch <- hauls |>
  dr_add_catch("Melanogrammus aeglefinus") |>
  collect()

catch |>
  mutate(w_hour = if_else(Year < 2004, NA, w_hour / 1000)) |>
  select(Year,
         `Numbers per hour`   = n_totalnumber_hour,
         `Kilograms per hour` = w_hour) |>
  tidyr::pivot_longer(-Year) |>
  mutate(name = factor(name, c("Numbers per hour", "Kilograms per hour"))) |>
  ggplot(aes(Year, value)) +
  stat_summary(fun.data = mean_cl_boot, size = 0.2) +
  expand_limits(y = 0) +
  facet_wrap(~ name, ncol = 1, scales = "free_y") +
  labs(x = NULL, y = NULL)
```

![](plots_files/figure-html/unnamed-chunk-3-1.png)

- Weights are in grams in the tables, so divide by 1000 for kilograms.
- Weights before 2004 are left out. Several countries submitted them far
  too low: the median weight per fish is 2 g before 2004 and 215 g
  after. Kept in, they would show a rise in biomass that is not there.
- `mean_cl_boot` needs the [Hmisc](https://hbiostat.org/R/Hmisc/)
  package. Catches are mostly zeros and a few large hauls, and a
  bootstrap makes no assumption about that shape.
- Hauls where a total was not recorded are left out, with a warning.

## Length frequency over time

`HL_length` has the numbers per hour in each length class. Sum them by
year and length, then divide by the number of hauls in that year.
Dividing by all hauls, not only those with haddock, keeps the zeros in
the mean. One panel per year, stacked, lets you follow the peaks from
year to year.

``` r

lf <- dr_con("HL_length") |>
  filter(latin == "Melanogrammus aeglefinus", Year >= 2016) |>
  semi_join(hauls, by = ".id") |>
  group_by(Year, length_cm = floor(length_cm)) |>
  summarise(n = sum(n_hour, na.rm = TRUE), .groups = "drop") |>
  collect()

n_hauls <- hauls |> count(Year, name = "hauls") |> collect()

lf |>
  left_join(n_hauls, by = "Year") |>
  ggplot(aes(length_cm, n / hauls)) +
  geom_col() +
  facet_wrap(~ Year, ncol = 1, strip.position = "right") +
  coord_cartesian(xlim = c(10, 50)) +
  labs(x = "Length (cm)", y = "Numbers per hour")
```

![](plots_files/figure-html/unnamed-chunk-5-1.png)

[`floor()`](https://rdrr.io/r/base/Round.html) puts every fish in a
whole-centimetre class; some countries measure haddock to the half
centimetre.
[`coord_cartesian()`](https://ggplot2.tidyverse.org/reference/coord_cartesian.html)
leaves out the odd very small or very large fish without dropping them
from the data.

A peak that moves to the right from one year to the next may be one year
class growing, but peaks of different ages can merge. Here the peak near
18 cm in 2020 is one-year-olds, and a year later the same fish make the
peak near 26 cm. Older fish overlap in length, so the peaks above 30 cm
in 2025 and 2026 hold several year classes.

## Numbers and weight at length

One species, one year and quarter: haddock in the first quarter of 2024.
The top panel is the length frequency in numbers, the bottom one in
weight.

`HL_length` has numbers, not weights.
[`dr_add_predicted_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md)
gives each length class a weight from a length–weight relationship. Use
the middle of the class, from
[`dr_add_length_mid()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md):
weight grows faster than length, so the lower edge gives too little.

``` r

hauls_2024 <- hauls |> filter(Year == 2024)
n_2024     <- hauls_2024 |> count() |> pull(n)

dr_con("HL_length") |>
  filter(latin == "Melanogrammus aeglefinus") |>
  semi_join(hauls_2024, by = ".id") |>
  dr_add_length_mid() |>
  dr_add_predicted_weight() |>
  group_by(length_cm = floor(length_cm)) |>
  summarise(`Numbers per hour`   = sum(n_hour, na.rm = TRUE),
            `Kilograms per hour` = sum(w_hour_pred, na.rm = TRUE) / 1000,
            .groups = "drop") |>
  collect() |>
  tidyr::pivot_longer(-length_cm) |>
  mutate(value = value / n_2024,
         name = factor(name, c("Numbers per hour", "Kilograms per hour"))) |>
  ggplot(aes(length_cm, value)) +
  geom_col() +
  facet_wrap(~ name, ncol = 1, scales = "free_y") +
  coord_cartesian(xlim = c(10, 50)) +
  labs(x = "Length (cm)", y = NULL)
```

![](plots_files/figure-html/unnamed-chunk-6-1.png)

The weight is estimated from length, so it will not match `w_hour`, the
weight measured on deck.

## Where it is caught

[`dr_add_cell()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_cell.md)
puts each haul in its ICES statistical rectangle. Group by rectangle and
decade, and take the mean.

``` r

by_cell <- hauls |>
  dr_add_cell() |>
  dr_add_catch("Melanogrammus aeglefinus") |>
  collect() |>
  mutate(decade = paste0(10 * (Year %/% 10), "s")) |>
  group_by(decade, cell_lon, cell_lat) |>
  summarise(n = mean(n_totalnumber_hour, na.rm = TRUE), .groups = "drop") |>
  mutate(n_class = cut(n,
                       breaks = c(-Inf, 0, 1, 10, 100, 500, 1000, 2500, 5000, Inf),
                       labels = c("0", "0-1", "1-10", "10-100", "100-500",
                                  "500-1,000", "1,000-2,500", "2,500-5,000",
                                  "over 5,000")))

coast <- map_data("world")

ggplot(by_cell) +
  geom_tile(aes(cell_lon, cell_lat, fill = n_class)) +
  geom_polygon(data = coast, aes(long, lat, group = group),
               fill = "grey80", colour = "grey50", linewidth = 0.2) +
  coord_quickmap(xlim = range(by_cell$cell_lon) + c(-1, 1),
                 ylim = range(by_cell$cell_lat) + c(-0.5, 0.5)) +
  scale_fill_viridis_d(option = "magma", direction = -1) +
  facet_wrap(~ decade) +
  labs(x = NULL, y = NULL, fill = "Numbers\nper hour")
```

![](plots_files/figure-html/unnamed-chunk-7-1.png)

Catches range from none to thousands per hour, so a continuous colour
scale spends most of its range on a few rectangles.
[`cut()`](https://rdrr.io/r/base/cut.html) puts the means into classes
that are finer where most rectangles are.

[`map_data()`](https://ggplot2.tidyverse.org/reference/map_data.html)
needs the [maps](https://github.com/adeckmyn/maps) package. A rectangle
is 1° of longitude by 0.5° of latitude; `dr_add_cell(size = 0.5)` gives
a finer grid.

## Share of hauls that catch it

[`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
also returns `present`, which is `TRUE` where the species was recorded
in the haul. Its mean is the share of hauls that caught it. This needs
no catch numbers at all, so it also works for species that were only
noted as present.

``` r

species <- c("Gadus morhua", "Melanogrammus aeglefinus",
             "Merlangius merlangus", "Pleuronectes platessa")

hauls |>
  dr_add_catch(species) |>
  collect() |>
  group_by(latin, Year) |>
  summarise(share = mean(present), .groups = "drop") |>
  ggplot(aes(Year, share)) +
  geom_line() +
  expand_limits(y = c(0, 1)) +
  facet_wrap(~ latin) +
  labs(x = NULL, y = "Share of hauls")
```

![](plots_files/figure-html/unnamed-chunk-8-1.png)

## Mean length over time

Average the middle of each length class, weighted by the numbers per
hour.

``` r

dr_con("HL_length") |>
  filter(latin %in% c("Gadus morhua", "Melanogrammus aeglefinus",
                      "Merlangius merlangus")) |>
  semi_join(hauls, by = ".id") |>
  dr_add_length_mid() |>
  group_by(latin, Year) |>
  summarise(mean_length = sum(n_hour * length_cm_mid, na.rm = TRUE) /
                          sum(n_hour, na.rm = TRUE),
            .groups = "drop") |>
  collect() |>
  ggplot(aes(Year, mean_length)) +
  geom_line() +
  facet_wrap(~ latin) +
  labs(x = NULL, y = "Mean length (cm)")
```

![](plots_files/figure-html/unnamed-chunk-9-1.png)

## Species mix

The same mean as in the first example, for several species at once,
shows how a group of fish shares the catch:

``` r

gadoids <- c("Gadus morhua", "Melanogrammus aeglefinus",
             "Merlangius merlangus", "Pollachius virens",
             "Trisopterus esmarkii")

hauls |>
  filter(Year >= 2004) |>
  dr_add_catch(gadoids) |>
  collect() |>
  group_by(Year, latin) |>
  summarise(kg = mean(w_hour, na.rm = TRUE) / 1000, .groups = "drop") |>
  ggplot(aes(Year, kg, fill = latin)) +
  geom_area() +
  labs(x = NULL, y = "Kilograms per hour", fill = NULL)
```

![](plots_files/figure-html/unnamed-chunk-10-1.png)

It starts in 2004, for the reason given in the first example. Add
`position = "fill"` to
[`geom_area()`](https://ggplot2.tidyverse.org/reference/geom_ribbon.html)
to show shares instead of kilograms.

## What these are not

Each example is a mean over hauls. It is not a stratified index, and it
treats every haul alike wherever it was taken. That is fine for a first
look at one survey with one gear. Comparing surveys or gears needs more
care.
