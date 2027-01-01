# csvguard

Command-line tool written in [Blood](https://github.com/anomalyco/blood) to inspect, validate, clean, transform, and check CSV datasets for machine learning.

## Features

- **Inspect & report:** `report`, `hist`, `balance`, `html` (self-contained page with strict CSP and escaped output), `json` (RFC 8259 JSON summary via `std.json`).
- **Validate:** `suggest` drafts starter rules; `check` evaluates `required`, `number`, `unique`, `date`, `min`, `max`, and `in` rules (exit code `0` when clean, `1` on problems).
- **Train/test safety:** `split` (deterministic seeded shuffle, optional stratified column), `fit` and `apply` (learns imputation, scaling, and category codes from training data only), `leak`, and `drift`.
- **Table transforms:** `head`, `tail`, `select`, `drop`, `where`, `sort`, `group` (multi-column length-prefixed keys), `dropna`, `fill`, `scale`, `encode`, `join`, `rename`, `sample`, `dates`, and `clean`.
- **Pipelines:** `run` executes commands from a text file and stops at the first non-zero exit code.
- **Safety hardening:** bounded no-symlink file reads (`100 MiB` data / `1 MiB` config), atomic output writes, pipeline path-traversal rejection, bounded join row explosion (`1,000,000` rows), non-finite float rejection (`NaN`/`Inf`), ANSI control-character sanitization on terminal output, CRLF CSV quoting, optional `--safe-csv` formula-injection neutralization, and strict CLI argument validation.

## Tech Stack

- **Language:** Blood (`0.0.23` pinned in CI and Docker)
- **Capabilities:** `.Env`, `.Fs`, `.Stdio` (no network or subprocess capabilities)
- **CI:** GitHub Actions (`.github/workflows/ci.yml`)
- **Container:** Multi-stage `debian:bookworm-slim` Docker image running as non-root UID `10001`

## Prerequisites

- [Blood compiler](https://github.com/anomalyco/blood/releases/tag/v0.0.23) `0.0.23` (or Docker — see [Docker](#docker) below)

## Installation & Build

```sh
blood check
blood lint
blood test --guard
blood build --release -o csvguard
```

On Windows, output to `csvguard.exe`.

## Configuration

`csvguard` is a stateless CLI tool and requires **no API keys, tokens, or database credentials**.
See [`.env.example`](.env.example) for optional Docker Compose variables (`CSVGUARD_IMAGE_TAG`, `CSVGUARD_ENV`).

## Usage

### Inspect Data

```sh
./csvguard report students.csv
./csvguard hist students.csv marks
./csvguard balance students.csv name
./csvguard html students.csv report.html
./csvguard json students.csv
```

### Validate

```sh
./csvguard suggest students.csv
./csvguard check students.csv rules.txt
```

Rules format (one per line):

```text
column required|number|unique|date|min N|max N|in a|b|c
```

- `check` exits with `0` when clean and `1` on problems (`2` on usage/I/O errors).
- `in` matches exact values (case-sensitive).
- `date` parses day-first dates (`YYYY-MM-DD`, `DD-MM-YYYY`, `DD/MM/YYYY`) and ignores times after a space or `T`.
- Review rules produced by `suggest`: they accept whatever values the current dataset already holds.

### Prepare for Training

```sh
./csvguard split students.csv 20
./csvguard split students.csv 20 name
./csvguard leak train.csv test.csv pass
./csvguard drift train.csv test.csv
./csvguard fit train.csv recipe.txt pass
./csvguard apply test.csv recipe.txt --out test_ready.csv
```

- `split` writes `train.csv` and `test.csv` atomically in the working directory, replacing existing files with those names.
- `fit` learns parameters from training data only and skips ID columns and text columns with more than 50 distinct values. Recipe fields escape `\`, `\t`, `\n`, and `\r`.
- In `apply`, unseen or empty categories become `-1`. Unknown recipe step types are rejected.

### Table Commands

Print CSV to stdout, or append `--out file.csv`:

```sh
./csvguard head students.csv 3
./csvguard tail students.csv 3
./csvguard select students.csv name,marks
./csvguard drop students.csv id
./csvguard where students.csv marks gt 80
./csvguard sort students.csv marks desc
./csvguard group students.csv name marks max
./csvguard group students.csv name,hours marks mean
./csvguard dropna students.csv
./csvguard fill students.csv marks median
./csvguard scale students.csv marks minmax
./csvguard encode students.csv name onehot
./csvguard join students.csv id other.csv
./csvguard rename students.csv marks score
./csvguard sample students.csv 3
./csvguard dates sales.csv date --out dated.csv
./csvguard clean students.csv clean.csv
```

Supported `where` operators: `==`, `!=`, `gt`, `lt`, `ge`, `le`, `has`.
Supported `group` reducers: `count`, `sum`, `mean`, `min`, `max`.

### Pipelines

```sh
./csvguard run pipeline.txt
```

One command per line, without the program name. Lines starting with `#` are comments. Paths with spaces are not supported, and pipeline paths cannot be absolute, use Windows drive prefixes, or contain `..` traversal segments.

### Flags

- `--keep-na`: treat `NA`, `N/A`, `NaN`, `nan`, `null`, and `NULL` as literal text instead of missing values.
- `--month-first`: parse US `MM/DD/YYYY` dates in `dates`.
- `--safe-csv`: prefix `'` on non-numeric CSV output cells that start with `=`, `+`, `-`, `@`, tab, or CR (mitigates spreadsheet formula injection, CWE-1236).

### Other

```sh
./csvguard version
```

## Docker

`csvguard` is a CLI binary rather than a web server, so the container exposes no network ports and there is no browser URL to open. The image uses a multi-stage `debian:bookworm-slim` build, verifies the Blood `0.0.23` release tarball by SHA-256, runs as non-root UID `10001`, drops all Linux capabilities, and uses a read-only root filesystem.

### Build & Run

```sh
# Build the image and initialize the service container
docker compose up --build -d

# Run commands interactively against the /data named volume (pre-seeded with sample files)
docker compose run --rm csvguard version
docker compose run --rm csvguard report students.csv
docker compose run --rm csvguard check students.csv rules.txt
docker compose run --rm csvguard clean students.csv clean.csv --safe-csv

# Or run against a host directory (read/write)
docker run --rm -v "$(pwd):/data" csvguard:1.6.0 report students.csv
```

### Logs, Stop & Reset

```sh
# View logs
docker compose logs -f

# Stop and remove containers
docker compose down

# Stop and delete the named volume data
docker compose down -v
```

### Scan the Image

```sh
docker scout cves csvguard:1.6.0
# or
trivy image csvguard:1.6.0
```

## Testing

```sh
blood check
blood lint
blood test --guard
```

## Project Structure

```text
.
├── .github/workflows/ci.yml   # Pinned CI workflow (check, lint, test, release build)
├── .dockerignore
├── .env.example
├── .gitignore
├── Dockerfile                 # Multi-stage hardened build (non-root, SHA-256 verified)
├── docker-compose.yml         # Read-only, cap_drop ALL, named volume
├── LICENSE                    # MIT License
├── package.blood              # Package manifest (csvguard 1.6.0)
├── main.blood                 # CLI entry point, argument validation, safe I/O, pipelines
├── csv.blood                  # Streaming O(n) quote-aware CSV parser
├── guard.blood                # Validation rules, finite number parser, column profiler
├── tools.blood                # Stats, correlation, balance, clean, CSV export, split
├── frame_ops.blood            # Table operations (filter, sort, group, fill, scale, encode, join)
├── groups.blood               # Multi-column grouping with length-prefixed keys
├── safety.blood               # fit, apply, leak, and drift checks
├── dates.blood                # Date parsing and year/month/weekday extraction
├── export.blood               # JSON (std.json) and CSP-protected HTML report exporters
├── hist.blood                 # Ten-bin text histogram
├── sample.blood               # Column rename and deterministic row sampling
├── suggest.blood              # Starter rule generator
├── pipeline.txt               # Example pipeline file
├── rules.txt                  # Example rules file
├── students.csv               # Example dataset
├── train.csv                  # Example training dataset
└── test.csv                   # Example test dataset
```

## Security Notes

- Input files are read via `std.sys.Fs.read_regular_bounded_nofollow` (rejects symlinks at the final path component, directories, FIFOs, devices, and files larger than `100 MiB` for data or `1 MiB` for rules/recipes/pipelines).
- Output files are written atomically via `std.sys.Fs.write_atomic` (exclusive sibling temp file + rename).
- HTML reports include `Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'` and escape `&`, `<`, `>`, `"`, and `'`.
- JSON output is encoded with `std.json.encode<str>`.
- Use `--safe-csv` when exporting CSV files that will be opened in spreadsheet applications.
- Terminal output derived from CSV headers, cell values, or paths sanitizes ASCII control characters (including ANSI ESC) via `clean_term`.

## Limits

- Designed for datasets that fit in memory (up to `100 MiB` per input file).
- `join` rejects Cartesian results exceeding `1,000,000` rows.
- `split` and `sample` use a deterministic non-cryptographic LCG PRNG seeded with `42` for reproducibility (not suitable for security-sensitive randomization).
- `leak` and `drift` are heuristic checks: zero warnings do not prove a dataset is free of leakage or drift.
- Pipeline files do not support paths containing spaces.

## Contributing

1. Run `blood check`, `blood lint`, and `blood test --guard` before submitting changes.
2. Keep changes focused and add unit tests for new logic or bug fixes.

## License

MIT — see [LICENSE](LICENSE).
