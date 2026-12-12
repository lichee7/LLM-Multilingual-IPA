#!/usr/bin/env python3
"""Download a fixed GitHub release, verify SHA-256 and extract independent ZIP parts."""
import argparse, hashlib, json, urllib.request, zipfile
from pathlib import Path

BASE='https://github.com/lichee7/LLM-Multilingual-IPA/releases/download/v1.0.0/'

def digest(p):
    h=hashlib.sha256()
    with p.open('rb') as f:
        for b in iter(lambda:f.read(8*1024*1024),b''):h.update(b)
    return h.hexdigest()

def fetch(url,path):
    req=urllib.request.Request(url,headers={'User-Agent':'LLM-Multilingual-IPA-v1.0.0'})
    temp=path.with_name(path.name+'.partial')
    with urllib.request.urlopen(req,timeout=120) as response,temp.open('wb') as f:
        while chunk:=response.read(8*1024*1024):f.write(chunk)
    temp.replace(path)

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--output',type=Path,default=Path('downloads'));args=ap.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    index=args.output/'release_assets.json';fetch(BASE+index.name,index)
    assets=json.loads(index.read_text())['assets']
    for item in assets:
        name=item['name'];assert Path(name).name==name
        path=args.output/name
        if not path.exists() or digest(path)!=item['sha256']:fetch(BASE+name,path)
        if digest(path)!=item['sha256']:raise RuntimeError('Checksum failed: '+name)
        print('Verified',name,flush=True)
        with zipfile.ZipFile(path) as z:
            for info in z.infolist():
                destination=(args.output/info.filename).resolve()
                if not destination.is_relative_to(args.output.resolve()):raise RuntimeError('Unsafe archive path')
            z.extractall(args.output)
    print('Dataset ready at',args.output/'dataset')

if __name__=='__main__':main()
