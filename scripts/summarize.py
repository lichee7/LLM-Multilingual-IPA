#!/usr/bin/env python3
"""Aggregate the released paper-primary scores; Python 3.10+, standard library."""
import argparse, collections, csv, gzip, math
from pathlib import Path

INVALID={'truncated','truncated_no_answer','invalid_json','parse_error','error','empty','invalid'}
# Literal "nan" can be a real IPA string (e.g. a prediction for Uyghur bread).
EMPTY={'','null','None','NA'}

def number(v):
    try:
        n=float(v)
        return n if math.isfinite(n) else None
    except (ValueError,TypeError):return None

def boolean(v):
    s=str(v).strip().lower()
    if s in {'true','1','1.0'}:return 1
    if s in {'false','0','0.0'}:return 0
    return None

def ratio(n,d):return n/d if d else ''

def write(path,rows):
    with path.open('w',newline='',encoding='utf-8') as f:
        w=csv.DictWriter(f,fieldnames=list(dict.fromkeys(k for r in rows for k in r)))
        w.writeheader();w.writerows(rows)

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('dataset',type=Path);ap.add_argument('--output',type=Path,default=Path('reproduced_metrics'))
    args=ap.parse_args();args.output.mkdir(parents=True,exist_ok=True)
    index=args.dataset/'metadata/manifest_full.csv'
    if not index.exists(): index=args.dataset/'manifest.csv'
    with index.open(encoding='utf-8-sig') as f: manifest=list(csv.DictReader(f))
    langs=[];runs=[]
    for entry in manifest:
        if entry['role']!='paper_primary' or not entry['score_path']:continue
        groups=collections.defaultdict(lambda:collections.Counter())
        path=args.dataset/entry['score_path']
        with gzip.open(path,'rt',encoding='utf-8-sig',newline='') as f:
            for r in csv.DictReader(f):
                iso=r.get('paper_iso') or r.get('iso') or r.get('study_iso') or r.get('belebele_variant')
                c=groups[iso];c['n']+=1
                specialist='strict_exact_match' in r
                if entry['task']=='ipa-qa':
                    valid=str(r.get('answer','')).strip() in {'A','B','C','D'}
                    correct=boolean(r.get('correct'))
                    if correct is None:correct=int(valid and r.get('answer')==r.get('gold_answer'))
                    ed=rf=None
                elif specialist:
                    valid=True;correct=boolean(r.get('strict_exact_match')) or 0
                    ed=number(r.get('strict_edits'));rf=number(r.get('strict_reference_tokens'))
                else:
                    valid=str(r.get('ipa','')).strip() not in EMPTY and str(r.get('status','')).strip().lower() not in INVALID
                    correct=boolean(r.get('correct'))
                    if correct is None:
                        error=boolean(r.get('word_error'));correct=1-error if error is not None else 0
                    ed=number(r.get('phoneme_edits') or r.get('edits'))
                    rf=number(r.get('reference_tokens') or r.get('ref_tokens'))
                c['correct']+=correct;c['valid']+=int(valid)
                if valid:c['answered_correct']+=correct
                if ed is not None and rf is not None:
                    c['edits']+=ed;c['ref_tokens']+=rf
                    if valid:c['answered_edits']+=ed;c['answered_ref_tokens']+=rf
        base={k:entry[k] for k in ['entry_id','task','model','shot','reasoning','input','run']}
        perlang=[]
        for iso,c in sorted(groups.items()):
            metrics=dict(n=c['n'],valid_rate=ratio(c['valid'],c['n']),accuracy_all=ratio(c['correct'],c['n']),
                accuracy_answered=ratio(c['answered_correct'],c['valid']),per_all=ratio(c['edits'],c['ref_tokens']),
                per_answered=ratio(c['answered_edits'],c['answered_ref_tokens']))
            langs.append(dict(base,iso=iso,**metrics));perlang.append(metrics)
        total=sum(groups.values(),collections.Counter())
        out=dict(base,scored_rows=total['n'],target_rows=entry['target_rows'],languages=len(groups),
            valid_rate_micro=ratio(total['valid'],total['n']),accuracy_all_micro=ratio(total['correct'],total['n']),
            accuracy_answered_micro=ratio(total['answered_correct'],total['valid']),
            per_all_micro=ratio(total['edits'],total['ref_tokens']),per_answered_micro=ratio(total['answered_edits'],total['answered_ref_tokens']))
        for k in ['valid_rate','accuracy_all','accuracy_answered','per_all','per_answered']:
            values=[r[k] for r in perlang if r[k]!=''];out[k+'_language_macro']=sum(values)/len(values) if values else ''
        runs.append(out)
    write(args.output/'paper_primary_language_metrics.csv',langs)
    write(args.output/'paper_primary_run_metrics.csv',runs)
    print(f'Wrote {len(runs)} conditions and {len(langs)} language-condition groups to {args.output}')

if __name__=='__main__':main()
