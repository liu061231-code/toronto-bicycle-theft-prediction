# Usage: Rscript src/predict.R model.rds months output.csv
args <- commandArgs(FALSE)
script <- gsub("~+~"," ",sub("^--file=","",args[grepl("^--file=",args)][1]),fixed=TRUE)
ROOT <- dirname(dirname(normalizePath(script)))
for(f in c("config","features","models","artifacts")) source(file.path(ROOT,"src",paste0(f,".R")))
cli <- commandArgs(TRUE)
if(length(cli)!=3) stop("Usage: Rscript src/predict.R model.rds months output.csv")
a <- readRDS(cli[1])
if (!grepl("^([1-9]|1[0-2])$", cli[2])) stop("months must be an integer in 1..12")
newdata <- forecast_from_artifact(a, as.integer(cli[2]))
newdata$model_id <- a$model_id
newdata$training_cutoff <- a$training_cutoff
newdata$data_hash <- a$data_hash
dir.create(dirname(cli[3]),recursive=TRUE,showWarnings=FALSE)
readr::write_csv(newdata,cli[3])
cat("Forecast is relative to artifact cutoff",a$training_cutoff,"not today's date.\n")
