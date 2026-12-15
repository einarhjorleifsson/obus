# Add `length_cm` and `accuracy`

Converts `LengthClass` to centimetres using `LengthCode`, and records
the measurement resolution that code implies.

## Usage

``` r
dr_add_length_cm(data, d = lifecycle::deprecated())
```

## Arguments

- data:

  A data frame or lazy table with `LengthCode` and `LengthClass`.

- d:

  **\[deprecated\]** Use `data`.

## Value

`data` with two added columns:

- `length_cm`:

  Length class in cm.

- `accuracy`:

  Resolution in cm: `"."` 0.1, `"0"` 0.5, `"1"` 1, `"2"` 2, `"5"` 5.

## See also

[`dr_add_length_mid`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md)
