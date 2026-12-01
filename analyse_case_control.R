#!/usr/bin/env Rscript
# AI-assisted scaffold: reviewed by the author; outputs are checked against README.md.
suppressPackageStartupMessages({library(readr); library(dplyr); library(ggplot2); library(broom)})
args <- commandArgs(trailingOnly=TRUE)
if (length(args)!=2) stop("Usage: analyse_case_control.R CLEANED.csv RESULTS_DIR")
input <- args[1]; out <- args[2]
dir.create(out, recursive=TRUE, showWarnings=FALSE); dir.create(file.path(out,"figures"), recursive=TRUE, showWarnings=FALSE)
d <- read_csv(input, show_col_types=FALSE)
if (!"status" %in% names(d)) stop("Cleaned data lacks status")
d$status <- as.integer(d$status); predictors <- setdiff(names(d),"status")
if (!length(predictors)) stop("No predictors available")

summary_rows <- lapply(predictors, function(v) {
  x <- d[[v]]
  if (is.numeric(x)) tibble(variable=v,type="numeric",control_mean=mean(x[d$status==0],na.rm=TRUE),case_mean=mean(x[d$status==1],na.rm=TRUE),n_nonmissing=sum(!is.na(x)))
  else tibble(variable=v,type="categorical",control_mean=NA_real_,case_mean=NA_real_,n_nonmissing=sum(!is.na(x)))
})
bind_rows(summary_rows) |> write_csv(file.path(out,"descriptive_table.csv"))

model_rows <- lapply(predictors, function(v) {
  x <- d[,c("status",v),drop=FALSE]
  x <- x[complete.cases(x),,drop=FALSE]
  if (nrow(x)<10 || n_distinct(x[[v]])<2) return(NULL)
  names(x)[2] <- "predictor"; fit <- tryCatch(glm(status~predictor,data=x,family=binomial()),error=function(e) NULL); if (is.null(fit)) return(NULL)
  tidy(fit,conf.int=TRUE,exponentiate=TRUE) |> filter(term!="(Intercept)") |> transmute(variable=v,term=term,n=nrow(x),odds_ratio=estimate,conf_low=conf.low,conf_high=conf.high,p_value=p.value)
})
results <- bind_rows(model_rows)
if (!nrow(results)) results <- tibble(variable=character(), term=character(), n=integer(), odds_ratio=numeric(), conf_low=numeric(), conf_high=numeric(), p_value=numeric())
if (nrow(results)) results <- results |> mutate(fdr=p.adjust(p_value,method="BH")) |> arrange(fdr)
write_csv(results,file.path(out,"association_results.csv"))

# Direct case-control comparisons: Wilcoxon for numeric variables and
# chi-square/Fisher's exact test for categorical variables.
comparison_rows <- lapply(predictors, function(v) {
  x <- d[,c("status",v),drop=FALSE]
  names(x)[2] <- "value"
  x <- x[complete.cases(x),,drop=FALSE]
  if (nrow(x) < 4) return(tibble(variable=v, comparison="Case vs control", method="Not tested", n=nrow(x), case_summary=NA_real_, control_summary=NA_real_, statistic=NA_real_, p_value=NA_real_, note="Fewer than 4 complete observations"))
  if (n_distinct(x$value) < 2) return(tibble(variable=v, comparison="Case vs control", method="Not tested", n=nrow(x), case_summary=NA_real_, control_summary=NA_real_, statistic=NA_real_, p_value=NA_real_, note="Variable has fewer than 2 observed values"))
  if (is.numeric(x$value)) {
    test <- tryCatch(wilcox.test(value ~ status, data=x, exact=FALSE), error=function(e) NULL)
    if (is.null(test)) return(tibble(variable=v, comparison="Numeric: case vs control", method="Not tested", n=nrow(x), case_summary=NA_real_, control_summary=NA_real_, statistic=NA_real_, p_value=NA_real_, note="Wilcoxon test failed"))
    tibble(variable=v, comparison="Numeric: case vs control", method="Wilcoxon rank-sum", n=nrow(x), case_summary=mean(x$value[x$status==1],na.rm=TRUE), control_summary=mean(x$value[x$status==0],na.rm=TRUE), statistic=unname(test$statistic), p_value=unname(test$p.value), note="")
  } else {
    tab <- table(x$value, x$status)
    if (nrow(tab) < 2 || ncol(tab) < 2) return(tibble(variable=v, comparison="Categorical: case vs control", method="Not tested", n=nrow(x), case_summary=NA_real_, control_summary=NA_real_, statistic=NA_real_, p_value=NA_real_, note="Only one observed group or level"))
    expected <- suppressWarnings(chisq.test(tab, correct=FALSE)$expected)
    use_fisher <- any(expected < 5)
    test <- if (use_fisher) fisher.test(tab) else chisq.test(tab, correct=FALSE)
    stat <- if (use_fisher) NA_real_ else unname(test$statistic)
    tibble(variable=v, comparison="Categorical: case vs control", method=if (use_fisher) "Fisher's exact" else "Chi-square", n=nrow(x), case_summary=NA_real_, control_summary=NA_real_, statistic=stat, p_value=unname(test$p.value), note="")
  }
})
comparison_results <- bind_rows(comparison_rows)
if (nrow(comparison_results)) comparison_results <- comparison_results |> mutate(fdr=p.adjust(p_value, method="BH")) |> arrange(fdr, variable)
write_csv(comparison_results, file.path(out,"group_comparison_results.csv"))

# Reproducibility manifest: one row per input variable and the method selected.
manifest <- tibble(variable=predictors, data_type=ifelse(vapply(d[predictors], is.numeric, logical(1)), "numeric", "categorical")) |>
  left_join(comparison_results |> select(variable, method, n, note), by="variable")
write_csv(manifest, file.path(out,"analysis_manifest.csv"))

numeric_vars <- predictors[vapply(d[predictors],is.numeric,logical(1))]
safe_name <- function(x) gsub("[^A-Za-z0-9]+", "_", x)
if (length(numeric_vars)) {
  for (v in numeric_vars) {
    p <- ggplot(d,aes(x=factor(status,labels=c("Control","Case")),y=.data[[v]],fill=factor(status))) +
      geom_boxplot(na.rm=TRUE,outlier.shape=NA) + geom_jitter(width=.12,alpha=.65,na.rm=TRUE) +
      labs(x="Group",y=v,title=paste(v,"in cases and controls")) + theme_minimal() + theme(legend.position="none")
    ggsave(file.path(out,"figures",paste0("numeric_",safe_name(v),"_case_control.png")),p,width=7,height=5,dpi=300)
  }
}
categorical_vars <- predictors[!vapply(d[predictors],is.numeric,logical(1))]
if (length(categorical_vars)) {
  for (v in categorical_vars) {
    plot_data <- d |> filter(!is.na(.data[[v]]), .data[[v]] != "") |> mutate(value=.data[[v]]) |> count(status, value) |> group_by(status) |> mutate(percent=100*n/sum(n))
    p <- ggplot(plot_data,aes(x=value,y=percent,fill=factor(status,labels=c("Control","Case")))) +
      geom_col(position="dodge") + labs(x=v,y="Percent",fill="Group",title=paste(v,"in cases and controls")) + theme_minimal() + theme(axis.text.x=element_text(angle=35,hjust=1))
    ggsave(file.path(out,"figures",paste0("categorical_",safe_name(v),"_case_control.png")),p,width=8,height=5,dpi=300)
  }
}
plot_results <- results |> filter(is.finite(odds_ratio), is.finite(conf_low), is.finite(conf_high), odds_ratio > 0, conf_low > 0, conf_high > 0)
if (nrow(plot_results)) { p <- ggplot(plot_results,aes(x=reorder(variable,odds_ratio),y=odds_ratio,ymin=conf_low,ymax=conf_high))+geom_pointrange()+geom_hline(yintercept=1,linetype=2)+coord_flip()+scale_y_log10()+labs(x=NULL,y="Odds ratio (log scale)",title="Univariable associations with case status")+theme_minimal(); ggsave(file.path(out,"figures/odds_ratios.png"),p,width=8,height=5,dpi=300) }
writeLines(capture.output(sessionInfo()),file.path(out,"session_info.txt"))
writeLines(c(
  "Case-control analysis methods",
  "- Numeric variables: Wilcoxon rank-sum test; boxplot with individual observations.",
  "- Categorical variables: chi-square test when expected counts are adequate; Fisher's exact test when any expected count is below 5; percentage bar chart.",
  "- Association analysis: one logistic-regression model per variable, with odds ratios and 95% confidence intervals.",
  "- Multiple testing: Benjamini-Hochberg false discovery rate correction.",
  "- Variables that cannot be tested remain in the comparison table with a reason."
), file.path(out,"methods_used.txt"))
