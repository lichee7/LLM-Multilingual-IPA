# Repository-relative inputs; optional command-line paths allow isolated outputs.
script_arg <- grep("^--file=", commandArgs(FALSE), value=TRUE)[1]
script_dir <- dirname(normalizePath(sub("^--file=", "", script_arg)))
ROOT <- dirname(script_dir)
args <- commandArgs(TRUE)
option <- function(name, default) {
  k <- match(name, args)
  if (is.na(k)) return(default)
  if (k == length(args)) stop(paste("Missing value for", name))
  args[k + 1L]
}
DATA_DIR <- option("--data-dir", file.path(ROOT, "data", "summary", "inputs"))
RES_DIR <- option("--results-dir", file.path(ROOT, "data", "summary", "statistics"))
out <- option("--output", file.path(ROOT, "outputs", "paper-model-checks"))
dir.create(out, recursive=TRUE, showWarnings=FALSE)
for (rq in c("rq1", "rq2", "rq3", "rq4")) dir.create(file.path(out, rq), recursive=TRUE, showWarnings=FALSE)
meta <- read.csv(file.path(DATA_DIR,'language_metadata_108.csv'))
g <- read.csv(file.path(DATA_DIR,'g2p_language_metrics.csv'))
g <- merge(g[g$shot==0 & g$reasoning=='off' & g$group=='core7',],meta,by='iso')
g$tier <- factor(g$resource_tier_3,c('High','Medium','Low'))
g$script <- relevel(factor(g$script_category),'Latin Alphabet')
g$family <- relevel(factor(g$macro_family),'Indo-European')
g$per_pct <- 100*g$per;g$wer_pct<-100*g$wer
sink(file.path(out,'main_recomputation.txt'),split=TRUE)
cat('Independent main-text recomputation\n')
print(friedman.test(t(tapply(g$per_pct,list(g$iso,g$model),identity))))
print(friedman.test(t(tapply(g$wer_pct,list(g$iso,g$model),identity))))
cat('RQ2 mean of language-level model means AUROC\n')
r <- read.csv(file.path(RES_DIR,'rq2/calibration_by_language.csv'))
print(mean(r$auroc,na.rm=TRUE))

# A balanced crossed-intercept model decomposes into orthogonal language,
# model and interaction spaces. This independently checks the stated model,
# rather than comparing it with a continuous-resource fit in another CSV.
Y <- tapply(g$per_pct,list(g$iso,g$model),identity)
d <- g[match(rownames(Y),g$iso),]
Ybar <- rowMeans(Y); mb <- colMeans(Y); grand <- mean(Y)
W <- sum((Y-outer(Ybar,rep(1,ncol(Y)))-outer(rep(1,nrow(Y)),mb)+grand)^2)
M <- nrow(Y)*sum((mb-grand)^2)
n <- nrow(Y);m <- ncol(Y)
fit <- function(form,method='REML') {
 X<-model.matrix(form,d);pX<-ncol(X)
 beta<-solve(crossprod(X),crossprod(X,Ybar))
 L<-m*sum((Ybar-X%*%beta)^2)
 nll<-function(logv) {
  v<-exp(logv);e<-v[1];la<-e+m*v[2];mo<-e+n*v[3];gr<-la+n*v[3]
  if(method=='REML') .5*((n-pX)*log(la)+(m-1)*log(mo)+(n-1)*(m-1)*log(e)+L/la+M/mo+W/e)
  else .5*(log(gr)+(n-1)*log(la)+(m-1)*log(mo)+(n-1)*(m-1)*log(e)+L/la+M/mo+W/e)
 }
 opt<-optim(log(c(W/((n-1)*(m-1)),max(L/(m*(n-pX)),1),50)),nll,method='BFGS',control=list(reltol=1e-12,maxit=2000))
 v<-exp(opt$par);vc<-(v[2]+v[1]/m)*solve(crossprod(X));vc[1,1]<-vc[1,1]+v[3]/m
 list(beta=drop(beta),se=sqrt(diag(vc)),nll=opt$value,variance=v,conv=opt$convergence)
}
f<-fit(~tier+script+family)
co<-data.frame(term=names(f$beta),estimate=f$beta,se=f$se)
cat('Table3 independent REML estimates / SE\n');print(co)
write.csv(co,file.path(out,'rq1/tier_model_coefficients.csv'),row.names=FALSE)
full<-fit(~tier+script+family,'ML')
lrt<-data.frame(block=c('tier','script','family'),df=c(2,4,7),chi2=c(2*(fit(~script+family,'ML')$nll-full$nll),2*(fit(~tier+family,'ML')$nll-full$nll),2*(fit(~tier+script,'ML')$nll-full$nll)))
lrt$p<-pchisq(lrt$chi2,lrt$df,lower.tail=FALSE);lrt$p_holm<-p.adjust(lrt$p,'holm')
print(lrt);write.csv(lrt,file.path(out,'rq1/tier_model_tests.csv'),row.names=FALSE)

# Exact three-block Shapley R2 for the specified categorical tiers.
shap <- function(dat,y) {
 blocks<-c('tier','script','family');rs<-numeric(8)
 for(mask in 1:7){sel<-blocks[as.logical(intToBits(mask)[1:3])];rs[mask+1]<-summary(lm(reformulate(sel,response=y),dat))$r.squared}
 vals<-numeric(3)
 for(j in 1:3) for(mask in 0:7) if(!as.logical(intToBits(mask)[j])) {
  k<-sum(as.logical(intToBits(mask)[1:3]));vals[j]<-vals[j]+factorial(k)*factorial(2-k)/factorial(3)*(rs[bitwOr(mask,bitwShiftL(1,j-1))+1]-rs[mask+1])
 }
 data.frame(block=blocks,R2=vals,share=100*vals/rs[8],total=rs[8])
}
d$per_pct<-rowMeans(Y)
d$wer_pct<-rowMeans(tapply(g$wer_pct,list(g$iso,g$model),identity))
for(y in c('per_pct','wer_pct'))for(nonhan in c(FALSE,TRUE)) {
 z<-shap(if(nonhan)droplevels(d[d$script!='Logographic (Han)',]) else d,y)
 cat('Shapley',y,'nonhan',nonhan,'\n');print(z)
 write.csv(z,file.path(out,paste0('Shapley_',y,'_',nonhan,'.csv')),row.names=FALSE)
}

q <- read.csv(file.path(DATA_DIR,'ipa_qa_primary6_lang_level.csv'))
q<-merge(q,meta,by='iso');q$delta_pp<-100*q$delta
q$ortho_pct<-100*q$ortho_acc;q$ipa_pct<-100*q$ipa_acc
q$loss_logit<-qlogis((q$ortho_acc*100+.5)/101)-qlogis((q$ipa_acc*100+.5)/101)
meanq<-aggregate(cbind(ortho_pct,ipa_pct,delta_pp)~iso,q,mean)
meanq<-merge(meanq,meta,by='iso')
cat('Table5 groups\n');print(aggregate(cbind(ortho_pct,ipa_pct,delta_pp)~script_category,meanq,mean));print(kruskal.test(delta_pp~script_category,meanq))
cat('logit script penalties\n')
z<-aggregate(loss_logit~model+script_category,q,mean)
la<-z[z$script_category=='Latin Alphabet',c('model','loss_logit')];names(la)[2]<-'latin'
z<-merge(z,la,by='model');z$penalty<-z$loss_logit-z$latin
print(z[z$script_category %in% c('Abugida','Logographic (Han)'),]);write.csv(z,file.path(out,'logit_script_penalties.csv'),row.names=FALSE)
cat('Non-Latin vs Latin gaps by model\n')
z<-aggregate(delta_pp~model+is_latin,q,mean);print(z)

cou<-read.csv(file.path(RES_DIR,'rq4/coupling_mean.csv'))
cou<-merge(cou,aggregate(token_tax~iso,q,function(x)mean(x,na.rm=TRUE)),by='iso')
base<-lm(delta_pp~script_category+macro_family,cou);plus<-update(base,.~.+per_pct)
taxbase<-lm(delta_pp~per_pct,cou);taxplus<-update(taxbase,.~.+token_tax)
cat('Additional PER:',summary(plus)$r.squared-summary(base)$r.squared,'total',summary(plus)$r.squared,'\n');print(anova(base,plus))
cat('Additional token tax:',summary(taxplus)$r.squared-summary(taxbase)$r.squared,'\n');print(anova(taxbase,taxplus))
sink()
