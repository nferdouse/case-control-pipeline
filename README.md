# Reproducible case-control analysis pipeline

This project is a template for a MGEN 613 case-control analysis. It accepts one CSV, validates and cleans it with Python, then performs descriptive statistics, logistic regression, multiple-testing correction, and figures in R. Bash orchestrates the complete run.

## Input contract

The CSV must contain either a binary `status` or `group` column (`case`/`control`, `1`/`0`, or `yes`/`no`) and one or more predictors. If the column is called `group`, Python renames it to `status` automatically. Numeric predictors are continuous; text predictors with at least two levels are categorical. An `id` column is removed if present. Do not commit patient data or genomic files.

## Requirements and run

Python 3.10+, R 4.2+, and Bash are required.

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
Rscript scripts/install_r_packages.R
bash run_pipeline.sh path/to/case_control.csv
```

The pipeline recreates `work/` and `results/` on each run. Outputs include the cleaned CSV, data-quality report, descriptive table, association results, figures, session information, and a pipeline log.

## Workflow

```mermaid
flowchart LR
  A[Raw case-control CSV] --> B[Bash: orchestrate]
  B --> C[Python: clean and QC]
  C --> D[Cleaned CSV]
  D --> E[R: statistics and figures]
  E --> F[Tables and PNG figures]
```

For any CSV with a binary `status` or `group` column, the pipeline automatically analyses every other column. Numeric variables use Wilcoxon rank-sum tests and boxplots with individual observations. Categorical variables use chi-square tests when expected counts are adequate, Fisher's exact tests when any expected count is below 5, and percentage bar charts. In addition, one logistic-regression model is fitted per variable with odds ratios and 95% confidence intervals. Complete-case observations are used per test and Benjamini-Hochberg FDR correction is applied. These are exploratory associations, not causal effects.

Every predictor column is listed in `group_comparison_results.csv`. If a test cannot be performed because a variable has too few complete observations or only one observed level, the row is retained with `method = Not tested` and an explanation in `note`.

The R step creates a separate comparison plot for every numeric variable (boxplot with individual observations) and every categorical variable (percent bar chart) in `results/figures/`.

`analysis_manifest.csv` records every input variable, its detected type, the selected test, the number of observations used, and any reason a test was not possible. `methods_used.txt` records the statistical methods used in that run.

## AI use and verification

AI assistance was used to draft the initial project structure and code comments. I checked the code by reading every function, testing valid and malformed toy inputs, checking outcome recoding and row counts, checking finite model outputs, and rerunning from a fresh environment. I remain responsible for adapting the question, data source/accession, column contract, statistical choices, and interpretation. AI-assisted sections are marked in code comments.

## Presentation checklist

State the focused question, data source/accession, sample size, methods and limitations. Show the workflow with Bash, Python, R, inputs, and outputs. Clone and run the README commands live. Explain the tables, odds ratios, confidence intervals, FDR, figures, and every script line you use.

## Browser platform

After installing Python and R packages, launch the local platform:

```bash
bash launch_platform.sh
```

Open `http://127.0.0.1:8000`, upload a CSV, and click **Run cleaning and analysis**. The browser displays the data-quality report, pipeline log, and links to every result. The same files are saved under `results/`; uploaded CSVs are saved under `uploads/`.

