# Usage: R_LIBS=/path/to/test/library Rscript --vanilla facets.R [results.csv]
# A failed assertion is recorded in the CSV and prevents a successful exit.
library(mfrmr)
args <- commandArgs(trailingOnly = TRUE)
out <- if (length(args)) args[[1L]] else "facets.csv"
stopifnot(packageVersion("mfrmr") == "0.4.25",
          normalizePath(find.package("mfrmr")) == normalizePath(file.path(.libPaths()[1L], "mfrmr")))
rows <- list()
check <- function(scope, test, ok, evidence) {
  rows[[length(rows) + 1L]] <<- data.frame(
    Scope = scope, Check = test, Passed = isTRUE(ok), Observed = paste(evidence, collapse = " | "))
}
close_enough <- function(a, b) isTRUE(all.equal(unname(a), unname(b), tolerance = 1e-7))
attempt <- function(expr) tryCatch(expr, error = identity)
rejected <- function(expr, pattern) {
  e <- attempt(expr)
  inherits(e, "error") && grepl(pattern, conditionMessage(e))
}
d <- load_mfrmr_data("example_core")
d$Form <- ifelse(as.numeric(sub("P","", d$Person)) %% 2 == 0, "Alpha", "Beta")
fs <- c("Rater", "Criterion")
f <- fit_mfrm(d, "Person", fs, "Score")
bad <- suppressWarnings(fit_mfrm(d, "Person", fs, "Score",control=list(maxit=1L)))
one <- d[d$Person=="P001" | (d$Form=="Alpha")== (d$Rater %in% c("R01","R02")),]
fb <- suppressWarnings(fit_mfrm(one,"Person",fs,"Score",population_formula=~Form,person_data=unique(one[c("Person","Form")]),warn_connectivity=FALSE))
pair <- list(across=c(R01=1,R03=-1),within=c(R01=1,R02=-1))
ct <- mfrm_contrasts(f, pair, "Rater")$estimates
v <- vcov(f, facet = "Rater")
expected_var <- v["R01","R01"] + v["R03","R03"] - 2*v["R01","R03"]
check("mfrm_contrasts", "model variance includes covariance",
      close_enough(ct$SE[1]^2, expected_var), ct$SE[1])
sw <- mfrm_contrasts(fb, pair, "Rater", se_type = "sandwich")
check("mfrm_contrasts", "one person supports only the between-panel link",
      identical(sw$estimates$Status, c("single_person_facet","provided")) &&
      all(is.na(vcov(sw)[1,])) && is.finite(sw$estimates$SE[2]), sw$estimates$Status)
check("mfrm_contrasts", "nonconvergence",
      all(is.na(mfrm_contrasts(bad, pair, "Rater")$estimates$SE)), bad$converged)

people <- unique(d[c("Person","Form")]); people$X <- (as.numeric(sub("P","",people$Person))%%5)-2
fg <- fit_mfrm(d,"Person",fs,"Score",population_formula=~Form*X,person_data=people)
groups <- function(reference) mfrm_group_contrasts(fg,"Form","X",c(-1,0,1,5),reference=reference)
a <- groups("Alpha")
b <- groups("Beta")
check("mfrm_group_contrasts", "swap reference and extrapolate",
      close_enough(a$Lower, -b$Upper) && all(is.finite(a$SE[c(1:3,5)])) &&
      a$Status[4]=="extrapolation" && is.na(a$SE[4]), a$Status)
design <- mfrm_change_design(expand.grid(ref=1:6,id=letters[1:3],visit=c("pre","post")),
                             "id","ref","visit", c("pre","post"))
change <- transform(subset(design$data, id!="c"), y=(ref+as.integer(id))%%3)
fc <- fit_mfrm(change,"ChangeReference","ChangeTarget","y",method="JML",
               rating_min=0,rating_max=2,control=list(xtreme=0,jml_penalty="none"))
tt <- mfrm_change_estimates(fc,design,p_adjust="holm")
check("mfrm_change_design / mfrm_change_estimates", "planned targets retained",
      identical(tt$Status, rep(c("provided","unobserved_contrast_level"), each=2)) &&
      all(tt$FamilySize[1:3]==3) && all(is.na(tt$pAdj[3:4])), tt$Status)
dd <- transform(d, File = ifelse(Rater %in% c("R01","R02"), "a","b"))
links <- check_mfrm_connectivity(dd,"Person",fs,"Score",rater_facet="Rater",response_id="File")
direct <- c(summary(links)$pair_counts$Direct, summary(links,"response")$pair_counts$Direct)
check("check_mfrm_connectivity", "person links versus response links", all(direct==c(6,2)), direct)

# Compare estimates only where the same model is fitted. Fixed values have no sampling interval.
linked <- anchor_to_baseline(d,f,"Person",fs,"Score","Rater")$fit
aa <- make_anchor_table(f, facets="Rater")
fixed <- mfrm_contrasts(linked,pair,"Rater")$estimates
check("anchor_to_baseline / make_anchor_table", "anchors retained",
      close_enough(fixed$Estimate,ct$Estimate) && nrow(aa)==4 &&
      all(is.na(fixed$SE) & fixed$Status=="fixed_by_design"), fixed$Status)
check("anchor_to_baseline / make_anchor_table", "failed source cannot become anchors",
      rejected(make_anchor_table(bad), "not inference-ready") &&
      rejected(anchor_to_baseline(d,bad,"Person",fs,"Score","Rater"),"not inference-ready"),
      bad$converged)
drift <- detect_anchor_drift(list(f,f),facets="Rater")$table
check("detect_anchor_drift", "same persons without cross-wave covariance",
      all(is.na(drift$SE) & is.na(drift$Flagged) & drift$Drift==0 &
          drift$Status=="cross_wave_covariance_unavailable"), unique(drift$Status))
ex <- data.frame(Essay=letters[1:8], Rater=rep(c("A","B"),each=4), Score=c(0,0,0,1,0,0,1,1))
bench <- fit_mfrm(ex,"Essay","Rater","Score",method="JML",warn_connectivity=FALSE,
                  anchors=data.frame(Facet="Essay",Level=ex$Essay,Anchor=0))
sens <- mfrm_anchor_sensitivity(bench, list(BA=c(A=-1,B=1)))
check("mfrm_anchor_sensitivity","one benchmark prevents separation",
      close_enough(sens$Estimate[1],-log(3)) && sum(sens$Status=="provided")==8 &&
      sens$Status[which(sens$ReleasedID=="d")]=="no_finite_contrast_mle",sens$Status)
for (k in c(1L,400L)) {
  fp <- suppressWarnings(fit_mfrm(d,"Person",fs,"Score",model="PCM",
                                    step_formula=~Rater+Criterion,control=list(maxit=k)))
  steps <- mfrm_step_thresholds(fp)
  count <- sum(is.finite(steps$table$SE))
  check("mfrm_step_thresholds",paste("iterations",k),
        count==if(k==1L) 0L else 48L, c(steps$audit_reason,count))
}
spec <- list(method="CML",model="PCM",step_facet="Criterion")
direct <- fit_mfrm(d,"Person",fs,"Score",method="CML",model="PCM",step_facet="Criterion")
staged <- step_mfrm_measure(mfrm_workflow(d,"Person",fs,"Score"),spec=spec)
full <- mfrm_analysis(d,"Person",fs,"Score",measure=list(spec=spec))
for (w in list(staged,full,update(unserialize(serialize(full,NULL))))) {
  stopifnot(w$fit$method=="CML", w$fit$model=="PCM", w$fit$step_facet=="Criterion",
            close_enough(w$fit$facets$Estimate,direct$facets$Estimate),
            close_enough(w$fit$steps$Estimate,direct$steps$Estimate))
}
check("fit_mfrm / step_mfrm_measure / mfrm_analysis","direct, staged, full, saved refit",
      rejected(fit_mfrm(d,method="MML",spec=list(method="CML")), "once"),unlist(spec))

# Sum-score probability from all 4^4 patterns at theta = 0.
plan <- unique(d[d$Rater=="R01",fs])
cl <- function(fit,cut) classification_table(fit,plan,list(logit=0),cut,theta=0)
cs <- cl(f,list(rubric_sum=10))
pat <- expand.grid(rep(list(0:3),4))
mass <- rep(1,nrow(pat))
for(j in 1:4) {
  loc <- sum(f$facets$Estimate[f$facets$Level %in% c("R01",plan$Criterion[j])])
  u <- exp(c(0,cumsum(-loc - f$steps$Estimate)))
  mass <- mass*(u/sum(u))[pat[[j]]+1L]
}
acc <- sum(mass[rowSums(pat)>=6])
check("classification_table", "rubric and category thresholds, independent enumeration",
      cs$cuts$ScoreCut==6 && close_enough(acc, cs$table$Accuracy[cs$table$Method=="lee_sum"]) &&
      identical(cs$table,cl(f,list(category_sum=6))$table), c(nrow(pat),acc))
check("classification_table","wrong units and nonconvergence",
      rejected(cl(f,list(fair=2.5)),"category_sum") &&
      rejected(cl(bad,list(category_sum=6)),"not ready"), bad$converged)
G <- mfrm_g_study(d,score="Score",facets=fs,method="urgenova")
D <- mfrm_d_study(G,data.frame(Rater=2L,Criterion=4L))
plans <- list(two=unique(d[d$Rater %in% c("R01","R02"),fs]))
pc <- mfrm_plan_comparison(f,plans,cut=list(logit=0))$comparison
var <- with(G$variance_components,setNames(Estimate,Component))
rel <- var["Person:Rater"]/2 + var["Person:Criterion"]/4 + var["Person:Rater:Criterion,e"]/8
absvar <- rel + var["Rater"]/2 + var["Criterion"]/4 + var["Rater:Criterion"]/8
ratio <- function(error) var["Person"]/(var["Person"]+error)
check("mfrm_g_study / mfrm_d_study / mfrm_plan_comparison","crossed design projection",
      close_enough(c(D$G,D$Phi,pc$G,pc$Phi),rep(c(ratio(rel), ratio(absvar)),2)) &&
      close_enough(pc$AbsSEM^2,absvar), c(D$G,D$Phi))
for (g in list(f,bad)) {
  bias <- estimate_bias(g,"Rater","Criterion")
  n <- c(sum(is.finite(bias$table$BiasSE)),sum(is.finite(bias$pairwise$ContrastSE)))
  check("estimate_bias",paste("converged",g$converged),
        all(n == if(g$converged) c(16,24) else 0),n)
}

# DFF. An explicit hold must reach the group SEs, summary, and automatic purification.
d$Form <- LETTERS[as.numeric(sub("P","",d$Person))%%3+1L]
f3 <- fit_mfrm(d,"Person",fs,"Score")
bad3 <- suppressWarnings(fit_mfrm(d,"Person",fs,"Score",control=list(maxit=1L)))
for(m in c("mml_lrt","cml_lrt","raju_welch","mh","logistic")) {
  screen <- analyze_dff(f3,"Rater","Form",method=m)
  check("analyze_dff",paste(m,"screen"),all(is.finite(screen$table$pAdj)),
        sum(is.finite(screen$table$pAdj)))
  for(hold in c(TRUE,FALSE)) {
    z <- if(hold) analyze_dff(f3,"Rater","Form",method=m,repeated="withhold") else
      analyze_dff(bad3,"Rater","Form",method=m)
    why <- if(hold) "repeated" else "nonconverged"
    nr <- c(sum(is.finite(z$table$pAdj)),sum(is.finite(z$pairwise$pAdj)))
    check("analyze_dff",paste(m,why,"omnibus and pairs"),
          nrow(z$table)==4 && nrow(z$pairwise)==12 && all(nr==0) &&
          all(is.na(z$table$Flagged)) && all(is.na(z$pairwise$Flagged)),nr)
    if(m!="mh") {
      nse <- c(sum(is.finite(z$group_estimates$SE)),sum(is.finite(summary(z)$group_estimates$SE)))
      check("analyze_dff",paste(m,why,"group SE and summary"),all(nse==0),nse)
    }
  }
}
ii <- d$Rater=="R01" & d$Form=="A"
d$Score[ii] <- pmin(d$Score[ii]+1L,4L)
altered <- fit_mfrm(d,"Person",fs,"Score")
for(m in c("mml_lrt","cml_lrt")) for(ng in 2:3) {
  purify <- function(repeated) analyze_dff(altered,"Rater","Form",method=m,
    reference=if(ng==2L) "A", focal=if(ng==2L) "B", repeated=repeated,purify=TRUE)
  pos <- purify("screen")
  check("analyze_dff",paste(m,ng,"groups positive control"),
        "R01" %in% pos$purification$split_elements,pos$purification$split_elements)
  z <- attempt(purify("withhold"))
  if (inherits(z,"error")) {
    check("analyze_dff",paste(m,ng,"groups repeated purification"),
          grepl("purif|repeated",conditionMessage(z)),conditionMessage(z))
  } else {
    history <- z$purification$history$Flagged
    check("analyze_dff",paste(m,ng,"groups repeated purification"),
          all(is.na(z$table$Flagged)) && !length(z$purification$split_elements) &&
          !any(nzchar(history,keepNA=TRUE),na.rm=TRUE),
          c(paste("flags",sum(!is.na(z$table$Flagged))),history,
            paste("split",paste(z$purification$split_elements,collapse=","))))
  }
}

# Equal frequencies for all nine pairs before applying the known A <= 1 rule.
d <- expand.grid(id=1:36,r=c("A","B")); d$y <- c(rep(0:2,12),rep(rep(0:2,each=3),4))
d <- d[d$r=="A" | d$id%%3>0, ]
plan <- transform(d[c("id","r")], Selected=id%%3>0, Initial=r=="A")
rec <- list(rater="r",plan=plan,sharing="score",missing="none",dependence="independent",cutoff=1)
rule <- list(assignment="random",sharing="score", ledger=transform(d[d$r=="A",],Selected=id%%3>0),probability=c(1,1,0))
contrast <- function(f,s=NULL) mfrm_contrasts(f,list(ab=c(A=1,B=-1)),"r",selection=s)
f <- fit_mfrm(d,"id","r","y",method="CML",rating_min=0,rating_max=2,rating_records=rec)
stopifnot(f$person_intervals$assumptions$sharing=="score", f$person_intervals$status=="withheld",
          "cml_score_selection" %in% f$person_intervals$hold_codes,
          all(is.na(confint(f,component="person"))))
check("mfrm_contrasts","explicit first-score selection",
      inherits(attempt(contrast(f,rule)),"mfrm_selection_withheld"),"A <= 1")
automatic <- attempt(contrast(f))
check("mfrm_contrasts","selection known from rating records",
      inherits(automatic,"mfrm_selection_withheld") ||
      (!inherits(automatic,"error") && all(is.na(automatic$estimates$SE))),
      if(inherits(automatic,"error")) conditionMessage(automatic) else
      with(automatic$estimates,c(Status,Estimate,Lower,Upper)))
conflict <- attempt(contrast(f,list(assignment="random",sharing="random")))
check("mfrm_contrasts","contradictory assignment",
      inherits(conflict,"error") || all(is.na(conflict$estimates$SE)),
      if(inherits(conflict,"error")) conditionMessage(conflict) else conflict$estimates$SelectionStatus)
interval <- confint(f)
check("confint.mfrm_fit","score-selected CML facet intervals",all(is.na(interval)),
      as.numeric(interval))
# Same input records but no process declaration, then an explicit constant sharing probability.
unmarked <- fit_mfrm(d,"id","r","y",method="CML",rating_min=0,rating_max=2)
flat <- rule
flat$probability <- rep(.5,3)
regular <- contrast(unmarked,flat)$estimates
check("mfrm_contrasts","no declaration and constant probability",
      is.finite(contrast(unmarked)$estimates$SE) && regular$SelectionStatus=="candidate" &&
        is.finite(regular$SE), regular$SelectionStatus)
g <- suppressWarnings(fit_mfrm(d,"id","r","y",method="MML",population_sd=1,
                                rating_min=0,rating_max=2,rating_records=rec))
review <- contrast(g,rule)$estimates
check("mfrm_contrasts","MML with verified first scores",review$SelectionStatus=="candidate",
      c(review$SelectionStatus,review$Status))
rule$ledger$y[1] <- 1
check("mfrm_contrasts","MML with changed first score",
      inherits(attempt(contrast(g,rule)),"mfrm_selection_withheld"),"A first score changed")

result <- do.call(rbind,rows)
write.csv(result,out,row.names=FALSE)
print(table(result$Passed))
if (nrow(result) != 56L || !all(result$Passed)) quit(status=1L)
